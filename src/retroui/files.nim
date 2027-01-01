## Files for apps that work with them (a file manager, an Open dialog, a
## backup tool): folder listings with sizes and dates, file types with their
## names and icons, readable sizes and times, free disk space, and file
## jobs -- copy, move, delete, zip, unzip, measure a folder -- that run a
## few milliseconds per frame, so the window stays alive and can show
## their progress and ask what to do when a name is taken. The trash
## (`moveToTrash`, `trashItems`) and undo of file operations (`remember`,
## `undo`) are here too, and the files' colour tags (`fileTags`,
## `setFileTags`, `taggedFiles`: kept with the file by Linux and macOS, else
## in the kit's own list); `retroui/filewidgets` shows files on screen.
##
## ```nim
## var items = listFolder(getHomeDir())
## sortFiles(items, bySize, descending = true)
## for f in items: echo f.name, "  ", sizeText(f.size), "  ", kindName(f)
## let job = newJob(jkCopy, [getHomeDir() / "notes.txt"], getTempDir())
## runAll(job)                     # (in an app: `run(job)` each frame)
## ```

import std/[os, times, strutils, algorithm, monotimes, hashes]
import threadstart
import uirelays/drivers/winimport   # (Windows' functions in the import table: winapi)
import gfx, icons, business, zip, tar, docfs, core, digest, busy
import std/tables
when compileOption("threads") and not defined(wasm):
  import std/[typedthreads, cpuinfo]
from uirelays/services import dataDir

when defined(windows):
  import std/widestrs
else:
  from std/posix import Statvfs, statvfs, Stat, stat, getuid, Dev, readlink

type
  FileTag* = enum
    ## The seven colour tags, as the Finder has them (`fileTags`, `setFileTags`).
    ftRed = "Red", ftOrange = "Orange", ftYellow = "Yellow", ftGreen = "Green", ftBlue = "Blue",
    ftPurple = "Purple", ftGray = "Gray"

  FileItem* = object
    ## A file or folder as a listing shows it.
    name*, path*: string    ## its name, and its whole path
    isDir*, isLink*, hidden*, readOnly*: bool
      ## a folder; a symbolic link; hidden (`hiddenFile`: its name starts
      ## with a dot, or the system hides it); not writable by this user
    size*: int64            ## bytes (folders: 0)
    modified*: Time         ## when it last changed
    stub*: bool             ## from a quick listing: size and date not read yet
    special*: bool          ## not a file to read: a device, a pipe, a socket (reading one may
                            ## never end; `specialFile` asks the system now)
    offline*: bool          ## its contents are not on this disk: a cloud file not fetched yet
                            ## (OneDrive's Files On-Demand), an archived one -- reading it
                            ## fetches it first, for as long as that takes (Windows; see
                            ## `offlineFile`). Shown as it is, and read only when it is opened
    tags*: set[FileTag]     ## its colour tags (`fileTags`), as the listing read them
    tagsKept*: bool         ## the system keeps its tags with the file (Linux's `user.xdg.tags`,
                            ## the Finder's): `tags` are those; else the kit's own list has them

  FileKind* = enum
    ## The kind of a file, by its extension (`kindOf`): for its icon
    ## (`kindIcon`) and the Type column.
    fkFolder, fkText, fkCode, fkDocument, fkImage, fkAudio, fkVideo,
    fkArchive, fkApp, fkOther

  SortKey* = enum
    ## What `sortFiles` sorts by.
    byName, bySize, byKind, byDate

# ---- listing ---------------------------------------------------------------------

when defined(windows):
  proc getFileAttributesW(path: WideCString): uint32
    {.stdcall, winapi: "kernel32", importc: "GetFileAttributesW".}
  type WinFileData = object
    attrs: uint32
    created, accessed, written: array[2, uint32]     # (FILETIME: its low half, its high half)
    sizeHigh, sizeLow: uint32
  proc getFileAttributesExW(path: WideCString; level: int32; data: ptr WinFileData): int32
    {.stdcall, winapi: "kernel32", importc: "GetFileAttributesExW".}
  const
    WinNone = 0xFFFFFFFF'u32
    WinReadOnly = 0x1'u32
    WinHidden = 0x2'u32 or 0x4'u32         # FILE_ATTRIBUTE_HIDDEN, _SYSTEM
    WinDir = 0x10'u32
    WinReparse = 0x400'u32                 # (a link, a junction)
    WinAway = 0x1000'u32 or 0x40000'u32 or 0x400000'u32
      # FILE_ATTRIBUTE_OFFLINE, _RECALL_ON_OPEN, _RECALL_ON_DATA_ACCESS: its contents (or the
      # folder's list) are with a cloud provider, fetched when it is opened or read

  proc winInfo(path: string; f: var FileItem): bool =
    ## What Windows says of `path` without opening it (opening a cloud
    ## file that is not here may fetch it): a folder or not, its size, its
    ## date, hidden, read only, away. False when it cannot be said so (a
    ## link, which is followed by opening it -- hidden and away are told
    ## all the same; a path that is not there).
    var d: WinFileData
    if getFileAttributesExW(newWideCString(path), 0, addr d) == 0: return false
    f.offline = (d.attrs and WinAway) != 0
    f.hidden = path.len > 3 and (d.attrs and WinHidden) != 0      # (a drive, C:\, is marked so itself)
    if (d.attrs and WinReparse) != 0 and not f.offline: return false
    f.isDir = (d.attrs and WinDir) != 0
    f.readOnly = (d.attrs and WinReadOnly) != 0
    f.size = if f.isDir: 0'i64 else: (int64(d.sizeHigh) shl 32) or int64(d.sizeLow)
    # (100 ns since 1601, as Nim's own `getFileInfo` turns it)
    let t = (int64(d.written[1]) shl 32) or int64(d.written[0])
    let since = t - 116444736000000000'i64
    f.modified = initTime(since div 10_000_000, int(since mod 10_000_000) * 100)
    true
elif defined(macosx) and not defined(ios):
  type MacStat {.importc: "struct stat", header: "<sys/stat.h>", pure, final.} = object
    st_flags: uint32
  proc macLstat(path: cstring; st: var MacStat): cint
    {.importc: "lstat", header: "<sys/stat.h>".}

proc hiddenFile*(path: string; name = path.extractFilename): bool =
  ## `path` is one a file manager leaves out until it is asked for hidden
  ## files: its name starts with a dot (everywhere), Windows marks it hidden
  ## or the system's (desktop.ini, $RECYCLE.BIN, System Volume Information),
  ## the Finder hides it (~/Library, the system's folders in /).
  if name.startsWith("."): return true
  when defined(windows):
    if path.len <= 3: return false      # (a drive: C:\ is marked so itself)
    let a = getFileAttributesW(newWideCString(path))
    a != WinNone and (a and WinHidden) != 0
  elif defined(macosx) and not defined(ios):
    var st: MacStat
    if macLstat(path.cstring, st) == 0 and (st.st_flags and 0x8000'u32) != 0:
      return true                       # UF_HIDDEN
    path.normalizedPath == (getHomeDir() / "Library").normalizedPath
  else:
    false

# ---- colour tags ---------------------------------------------------------------------

const XattrTags = (defined(linux) or defined(android) or defined(macosx)) and not defined(wasm)
  ## (the system keeps tags with a file: extended attributes)

const finderColor: array[FileTag, int] = [6, 7, 5, 2, 4, 3, 1]
  ## (the Finder's number for each: 1 Gray, 2 Green, 3 Purple, 4 Blue, 5 Yellow, 6 Red, 7 Orange)

proc tagColor*(t: FileTag): Color =
  ## The colour a tag is drawn in (the Finder's).
  case t
  of ftRed: color(255, 69, 58)
  of ftOrange: color(255, 159, 10)
  of ftYellow: color(255, 204, 0)
  of ftGreen: color(48, 199, 89)
  of ftBlue: color(10, 132, 255)
  of ftPurple: color(191, 90, 242)
  of ftGray: color(152, 152, 157)

proc utf8Of(c: int): string =
  ## (a code point as UTF-8)
  if c < 0x80: result.add char(c)
  elif c < 0x800:
    result.add char(0xC0 or (c shr 6))
    result.add char(0x80 or (c and 0x3F))
  elif c < 0x10000:
    result.add char(0xE0 or (c shr 12))
    result.add char(0x80 or ((c shr 6) and 0x3F))
    result.add char(0x80 or (c and 0x3F))
  else:
    result.add char(0xF0 or (c shr 18))
    result.add char(0x80 or ((c shr 12) and 0x3F))
    result.add char(0x80 or ((c shr 6) and 0x3F))
    result.add char(0x80 or (c and 0x3F))

proc codePoints(s: string): seq[int] =
  ## (UTF-8 to code points; a broken byte as itself)
  var i = 0
  while i < s.len:
    let b = ord(s[i])
    let n = if b < 0x80: 1 elif b shr 5 == 6: 2 elif b shr 4 == 14: 3 elif b shr 3 == 30: 4 else: 1
    if n == 1 or i + n > s.len:
      result.add b
      inc i
      continue
    var c = b and (0xFF shr (n + 1))
    for k in 1 ..< n: c = (c shl 6) or (ord(s[i + k]) and 0x3F)
    result.add c
    i += n

proc bplistStrings*(data: string): seq[string] =
  ## The strings of a binary property list that is an array of them (the Finder's tags, as it
  ## keeps them in `com.apple.metadata:_kMDItemUserTags`). Empty when it is not one.
  if data.len < 40 or not data.startsWith("bplist00"): return
  proc be(at, n: int): int =
    if at < 0 or at + n > data.len: return -1
    for i in 0 ..< n: result = (result shl 8) or ord(data[at + i])
  let t = data.len - 32
  let offSize = ord(data[t + 6])
  let refSize = ord(data[t + 7])
  let count = be(t + 8, 8)
  let top = be(t + 16, 8)
  let table = be(t + 24, 8)
  if offSize notin 1 .. 8 or refSize notin 1 .. 8 or count <= 0 or count > 100_000 or
     top < 0 or top >= count or table < 8: return
  proc offsetOf(i: int): int = be(table + i * offSize, offSize)
  proc lengthAt(at: var int; info: int): int =
    if info < 15: return info
    if at >= data.len or (ord(data[at]) shr 4) != 1: return -1
    let n = 1 shl (ord(data[at]) and 3)
    result = be(at + 1, n)
    at += 1 + n
  proc stringAt(o: int): string =
    if o < 8 or o >= t: return
    let m = ord(data[o])
    var at = o + 1
    let n = lengthAt(at, m and 15)
    if n < 0: return
    case m shr 4
    of 5:                                    # ASCII
      if at + n <= t: result = data[at ..< at + n]
    of 6:                                    # UTF-16, big end first
      if at + 2 * n > t: return
      var i = 0
      while i < n:
        var c = (ord(data[at + 2*i]) shl 8) or ord(data[at + 2*i + 1])
        inc i
        if c in 0xD800 .. 0xDBFF and i < n:
          let lo = (ord(data[at + 2*i]) shl 8) or ord(data[at + 2*i + 1])
          if lo in 0xDC00 .. 0xDFFF:
            c = 0x10000 + ((c - 0xD800) shl 10) + (lo - 0xDC00)
            inc i
        result.add utf8Of(c)
    else: discard
  let o = offsetOf(top)
  if o < 8 or o >= t or (ord(data[o]) shr 4) != 0xA: return
  var at = o + 1
  let n = lengthAt(at, ord(data[o]) and 15)
  for k in 0 ..< max(0, n):
    let r = be(at + k * refSize, refSize)
    if r >= 0 and r < count: result.add stringAt(offsetOf(r))

proc bplistOf*(strings: openArray[string]): string =
  ## A binary property list of `strings` as an array (what `bplistStrings` reads).
  proc lenMark(s: var string; kind, n: int) =
    if n < 15: s.add char((kind shl 4) or n)
    else:
      s.add char((kind shl 4) or 15)
      if n < 256: s.add '\x10' & char(n)
      elif n < 65536: s.add '\x11' & char(n shr 8) & char(n and 255)
      else: s.add '\x12' & char(n shr 24) & char((n shr 16) and 255) & char((n shr 8) and 255) & char(n and 255)
  let count = strings.len + 1
  let refSize = if count < 256: 1 else: 2
  result = "bplist00"
  var offsets = @[result.len]
  lenMark(result, 0xA, strings.len)
  for i in 1 .. strings.len:
    if refSize == 2: result.add char(i shr 8)
    result.add char(i and 255)
  for s in strings:
    offsets.add result.len
    var ascii = true
    for c in s:
      if ord(c) >= 0x80: ascii = false
    if ascii:
      lenMark(result, 5, s.len)
      result.add s
    else:
      var units: seq[int]
      for c in codePoints(s):
        if c >= 0x10000:
          units.add 0xD800 + ((c - 0x10000) shr 10)
          units.add 0xDC00 + ((c - 0x10000) and 0x3FF)
        else: units.add c
      lenMark(result, 6, units.len)
      for u in units: result.add char(u shr 8) & char(u and 255)
  let table = result.len
  let offSize = if table < 256: 1 elif table < 65536: 2 else: 4
  for o in offsets:
    for i in countdown(offSize - 1, 0): result.add char((o shr (8 * i)) and 255)
  result.add "\0\0\0\0\0\0" & char(offSize) & char(refSize)
  for v in [count, 0, table]:
    let w = int64(v)                       # (8 bytes each: a 32-bit int shifted 56 is undefined)
    for i in countdown(7, 0): result.add char((w shr (8 * i)) and 255)

when XattrTags:
  when defined(macosx):
    proc cGetXattr(path, name: cstring; value: pointer; size: csize_t; position: uint32;
                   options: cint): int {.importc: "getxattr", header: "<sys/xattr.h>".}
    proc cSetXattr(path, name: cstring; value: pointer; size: csize_t; position: uint32;
                   options: cint): cint {.importc: "setxattr", header: "<sys/xattr.h>".}
    proc cRemoveXattr(path, name: cstring; options: cint): cint
      {.importc: "removexattr", header: "<sys/xattr.h>".}
    const TagAttr = "com.apple.metadata:_kMDItemUserTags"
    proc getX(path: string; at: pointer; size: int): int =
      cGetXattr(path.cstring, TagAttr, at, csize_t(size), 0, 0)
    proc setX(path, value: string): bool =
      cSetXattr(path.cstring, TagAttr, unsafeAddr value[0], csize_t(value.len), 0, 0) == 0
    proc removeX(path: string): bool = cRemoveXattr(path.cstring, TagAttr, 0) == 0
  else:
    proc cGetXattr(path, name: cstring; value: pointer; size: csize_t): int
      {.importc: "getxattr", header: "<sys/xattr.h>".}
    proc cSetXattr(path, name: cstring; value: pointer; size: csize_t; flags: cint): cint
      {.importc: "setxattr", header: "<sys/xattr.h>".}
    proc cRemoveXattr(path, name: cstring): cint {.importc: "removexattr", header: "<sys/xattr.h>".}
    const TagAttr = "user.xdg.tags"
    proc getX(path: string; at: pointer; size: int): int =
      cGetXattr(path.cstring, TagAttr, at, csize_t(size))
    proc setX(path, value: string): bool =
      cSetXattr(path.cstring, TagAttr, unsafeAddr value[0], csize_t(value.len), 0) == 0
    proc removeX(path: string): bool = cRemoveXattr(path.cstring, TagAttr) == 0
  var cErrno {.importc: "errno", header: "<errno.h>".}: cint
  const NoAttr = when defined(macosx): 93 else: 61       # ENOATTR, ENODATA: none set

proc systemTagRaw(path: string): tuple[kept: bool; raw: string] =
  ## (the system's tags of `path` as it keeps them; `kept` false where it keeps none: another
  ## system, a disk that cannot)
  when XattrTags:
    if isDocPath(path): return
    # (a listing asks this of every file: most have none -- no string made for them)
    var small: array[256, char]
    var n = getX(path, addr small[0], small.len)
    if n < 0:
      if cErrno == NoAttr: return (true, "")
      if cErrno != 34: return                # (ERANGE: more than there was room for)
      n = getX(path, nil, 0)                 # (how much there is)
      if n <= 0: return
      var raw = newString(n)
      n = getX(path, addr raw[0], n)
      if n < 0: return
      raw.setLen(n)
      result.raw = move raw
    elif n > 0:
      result.raw = newString(n)
      copyMem(addr result.raw[0], addr small[0], n)
    result.kept = true
  else: discard

proc systemTagNames(path: string): tuple[kept: bool; names: seq[string]] =
  ## (the tags the system keeps with `path`, as they are written -- the Finder's "Red\n6")
  let (kept, raw) = systemTagRaw(path)
  result.kept = kept
  if raw.len == 0: return
  when defined(macosx): result.names = bplistStrings(raw)
  else:
    for x in raw.split(','):
      if x.strip.len > 0: result.names.add x.strip

proc tagOfName(name: string): tuple[ok: bool; tag: FileTag] =
  ## (one of the seven: by the Finder's number after its name -- in any language --, or by name)
  let nl = name.find('\n')
  if nl >= 0:
    try:
      let k = parseInt(name[nl + 1 .. ^1].strip)
      for t in FileTag:
        if finderColor[t] == k: return (true, t)
    except ValueError: discard
    return
  for t in FileTag:
    if cmpIgnoreCase(name, $t) == 0: return (true, t)

proc systemTags*(path: string): tuple[kept: bool; tags: set[FileTag]] =
  ## The colour tags the system keeps with `path` -- Linux's `user.xdg.tags` (Dolphin's, Nautilus'
  ## with an extension), the Finder's on macOS --; `kept` false where it keeps none (Windows, a
  ## phone's shared storage, a disk that cannot). Asks the disk: for a listing's worker.
  let (kept, names) = systemTagNames(path)
  result.kept = kept
  for n in names:
    let (ok, t) = tagOfName(n)
    if ok: result.tags.incl t

var tagList: Table[string, set[FileTag]]
var tagListRead = false

proc tagListPath(): string = dataDir("retroui") / "tags.txt"

proc readTagList() =
  if tagListRead: return
  tagListRead = true
  try:
    for l in lines(tagListPath()):
      let tab = l.find('\t')
      if tab <= 0: continue
      var ts: set[FileTag]
      for n in l[0 ..< tab].split(','):
        let (ok, t) = tagOfName(n)
        if ok: ts.incl t
      if ts != {}: tagList[l[tab + 1 .. ^1]] = ts
  except CatchableError: discard

proc writeTagList() =
  var s = ""
  for p, ts in tagList:
    var names: seq[string]
    for t in ts: names.add $t
    s.add names.join(",") & "\t" & p & "\n"
  try:
    createDir(tagListPath().parentDir)
    writeWhole(tagListPath(), s)
  except CatchableError: discard

proc listedTags*(path: string): set[FileTag] =
  ## The tags the kit's own list has for `path` (where the system keeps none with the file).
  readTagList()
  tagList.getOrDefault(path)

proc noteFileTags*(path: string; tags: set[FileTag]) =
  ## The system's tags of `path`, seen in a listing, put in the kit's list (so `taggedFiles` finds
  ## files tagged in the Finder or Dolphin once they were listed).
  readTagList()
  if tagList.getOrDefault(path) == tags: return
  if tags == {}: tagList.del path else: tagList[path] = tags
  writeTagList()

proc fileTags*(path: string): set[FileTag] =
  ## The colour tags of `path`: those the system keeps with it (`systemTags`), else the kit's own
  ## list's (Windows, phones). On the window's thread.
  let (kept, tags) = systemTags(path)
  if kept: tags else: listedTags(path)

proc setFileTags*(path: string; tags: set[FileTag]): bool {.discardable.} =
  ## Gives `path` the colour tags `tags` (none: takes them off): with the file where the system
  ## keeps them -- other tags it has (a Finder tag of the user's own) stay --, and in the kit's own
  ## list, which `taggedFiles` reads. True when the system kept them with the file. On the window's
  ## thread.
  readTagList()
  if tags == {}: tagList.del path else: tagList[path] = tags
  writeTagList()
  when XattrTags:
    let (kept, names) = systemTagNames(path)
    if not kept: return false
    var keep: seq[string]
    for n in names:
      if not tagOfName(n).ok: keep.add n
    for t in tags:
      when defined(macosx): keep.add $t & "\n" & $finderColor[t]
      else: keep.add $t
    if keep.len == 0: return removeX(path) or cErrno == NoAttr
    when defined(macosx): setX(path, bplistOf(keep))
    else: setX(path, keep.join(","))
  else: false

proc toggleFileTag*(path: string; tag: FileTag): set[FileTag] {.discardable.} =
  ## `tag` put on `path`, or taken off when it has it; the tags it has now.
  result = fileTags(path)
  if tag in result: result.excl tag else: result.incl tag
  setFileTags(path, result)

proc taggedFiles*(tag: FileTag): seq[string] =
  ## The files and folders with `tag` the kit knows of -- tagged with `setFileTags`, or seen with it
  ## in a listing --, by name; those gone or no longer tagged are left out (and forgotten).
  readTagList()
  var gone: seq[string]
  for p, ts in tagList:
    if tag notin ts: continue
    if not (fileExists(p) or dirExists(p)):
      gone.add p
      continue
    let (kept, now) = systemTags(p)
    if kept and tag notin now:
      gone.add p
      continue
    result.add p
  if gone.len > 0:
    for p in gone:
      let (kept, now) = systemTags(p)
      if kept and now != {} and (fileExists(p) or dirExists(p)): tagList[p] = now
      else: tagList.del p
    writeTagList()
  result.sort(proc (a, b: string): int = cmpIgnoreCase(a.extractFilename, b.extractFilename))

proc copyFileTags*(src, dst: string) =
  ## The colour tags of `src` given to `dst`, a copy of it: with the file where the system keeps
  ## them (as they are, the user's own tags too) and in the kit's list. A copy job does it for each
  ## file and folder it copies. On the window's thread.
  when XattrTags:
    let (kept, raw) = systemTagRaw(src)
    if kept and raw.len > 0 and not isDocPath(dst): discard setX(dst, raw)
  let l = listedTags(src)
  if l != {}: noteFileTags(dst, l)

proc moveFileTags*(src, dst: string) =
  ## The kit's list follows a file or folder moved or renamed from `src` to `dst` (the system's
  ## tags go with the file by themselves).
  readTagList()
  var moved: seq[(string, string, set[FileTag])]
  for p, ts in tagList:
    if p == src: moved.add (p, dst, ts)
    elif p.startsWith(src & DirSep): moved.add (p, dst & p[src.len .. ^1], ts)
  if moved.len == 0: return
  for (a, b, ts) in moved:
    tagList.del a
    tagList[b] = ts
  writeTagList()

proc infoOf*(path: string): FileItem =
  ## What is known about `path` (it follows symbolic links).
  result.path = path
  result.name = path.extractFilename
  if result.name.len == 0: result.name = path
  result.hidden = hiddenFile(path, result.name)
  when defined(windows):
    # (without opening it: a cloud file that is not here would be fetched)
    if not isDocPath(path):
      var w = FileItem()
      if winInfo(path, w):
        result.isDir = w.isDir
        result.size = w.size
        result.modified = w.modified
        result.readOnly = w.readOnly
        result.offline = w.offline
        result.isLink = false
        if result.isDir and path.len <= 3: result.name = path   # "C:\"
        return
      result.offline = w.offline
  try:
    let i = getFileInfo(path, followSymlink = true)
    result.isDir = i.kind in {pcDir, pcLinkToDir}
    result.special = i.isSpecial
    result.size = if result.isDir: 0 else: i.size
    result.modified = i.lastWriteTime
    result.readOnly = fpUserWrite notin i.permissions
    result.isLink = symlinkExists(path)
    when defined(windows):
      if result.isDir and path.len <= 3: result.name = path   # "C:\"
  except OSError:
    result.isLink = symlinkExists(path)
  when not defined(windows):
    let (kept, tags) = systemTags(path)
    result.tagsKept = kept
    result.tags = tags

proc offlineFile*(path: string): bool =
  ## `path`'s contents are not on this disk: a cloud file that was not
  ## fetched (OneDrive's Files On-Demand and its like), an archived one.
  ## Reading it fetches it first -- for as long as the network takes, for
  ## ever without one -- so a file manager shows it and reads nothing of
  ## it until the user opens it. Windows says so of a file; false elsewhere,
  ## and for what is not there.
  when defined(windows):
    if isDocPath(path): return false
    let a = getFileAttributesW(newWideCString(path))
    a != WinNone and (a and WinAway) != 0
  else: false

proc specialFile*(path: string): bool =
  ## `path` is not a file to read: a device, a pipe or a socket (/dev/tty,
  ## a FIFO, /proc/self/fd/0). Opening or reading one may wait for ever, so
  ## a file manager shows it and reads nothing of it. Asked of the system
  ## now (a link: of what it leads to); false for what is not there, and
  ## for another app's documents.
  if isDocPath(path): return false
  try: getFileInfo(path, followSymlink = true).isSpecial
  except OSError: false

proc listFolder*(dir: string; showHidden = false; quick = false): seq[FileItem] =
  ## The files and folders in `dir`. Raises `OSError` if it cannot be read.
  ## One `stat` per entry: the entry's kind comes with the listing. A
  ## folder of another app given through its provider (`docfs`) is listed
  ## by the provider. `quick`: names and kinds only, no `stat` (items are
  ## `stub`) -- many times faster on slow storage (a phone's shared
  ## storage, network drives), for showing a folder at once.
  strictIo("a folder listed", dir)   # (RETRO_STRICT: `folderAsync` would not)
  if isDocPath(dir):
    for e in docList(dir):
      if not showHidden and e.name.startsWith("."): continue
      result.add FileItem(path: e.path, name: e.name, hidden: e.name.startsWith("."),
                          isDir: e.isDir, size: (if e.isDir: 0 else: e.size),
                          modified: e.modified)
    return
  for kind, p in walkDir(dir, checkDir = true):
    let n = p.extractFilename
    when defined(windows):
      # (asked of Windows once, by the path: hidden, a cloud file not here, and -- unless
      # it is a link -- all the rest, without opening the file)
      var w = FileItem()
      let known = winInfo(p, w)
      let hidden = n.startsWith(".") or w.hidden
      if not showHidden and hidden: continue
      var f = FileItem(path: p, name: n, hidden: hidden,
                       isLink: kind in {pcLinkToFile, pcLinkToDir},
                       isDir: kind in {pcDir, pcLinkToDir}, stub: quick, offline: w.offline)
      if quick:
        result.add f
        continue
      if known:
        f.isDir = w.isDir
        f.size = w.size
        f.modified = w.modified
        f.readOnly = w.readOnly
        result.add f
        continue
    else:
      let hidden = hiddenFile(p, n)
      if not showHidden and hidden: continue
      var f = FileItem(path: p, name: n, hidden: hidden,
                       isLink: kind in {pcLinkToFile, pcLinkToDir},
                       isDir: kind in {pcDir, pcLinkToDir}, stub: quick)
      if quick:
        result.add f
        continue
    try:
      let i = getFileInfo(p, followSymlink = true)
      f.isDir = i.kind in {pcDir, pcLinkToDir}
      f.special = i.isSpecial
      f.size = if f.isDir: 0 else: i.size
      f.modified = i.lastWriteTime
      f.readOnly = fpUserWrite notin i.permissions
    except OSError: discard
    when not defined(windows):
      (f.tagsKept, f.tags) = systemTags(p)    # (one more question of the disk: where tags are kept)
    result.add f

proc subFolders*(dir: string; showHidden = false): seq[string] =
  ## The folders in `dir`, sorted by name (empty if it cannot be read).
  try:
    for (kind, p) in vWalk(dir):
      if kind in {pcDir, pcLinkToDir} and (showHidden or not hiddenFile(p)):
        result.add p
  except OSError: discard
  result.sort(proc (a, b: string): int =
    cmpIgnoreCase(a.extractFilename, b.extractFilename))

proc hasSubFolders*(dir: string; showHidden = false): bool =
  ## `dir` has folders in it (hidden ones count only with `showHidden`).
  try:
    for (kind, p) in vWalk(dir):
      if kind in {pcDir, pcLinkToDir} and (showHidden or not hiddenFile(p)): return true
  except OSError: discard

# ---- kinds ------------------------------------------------------------------------

const kindsByExt = [       # (0.99.48: the words of each in one text, nothing made as the program starts)
  (fkText, "txt md log csv tsv ini cfg conf rst srt nfo readme"),
  (fkCode, "nim nims nimble c h cpp hpp cc m js ts py rb go rs java kt swift sh bat ps1 json " &
    "xml html htm css yaml yml toml sql lua php cs pl zig v d asm"),
  (fkDocument, "pdf doc docx odt rtf xls xlsx ods ppt pptx odp epub"),
  (fkImage, "png jpg jpeg gif bmp webp svg ico tif tiff heic heif psd"),
  (fkAudio, "mp3 wav ogg opus flac m4a aac wma mid midi amr"),
  (fkVideo, "mp4 mkv avi mov webm wmv 3gp m4v flv mpg mpeg"),
  (fkArchive, "zip rar 7z tar gz tgz bz2 xz zst jar iso"),
  (fkApp, "apk exe msi app deb rpm appimage so dll dylib bin")]

proc extOf*(name: string): string =
  ## "Photo.JPG" -> "jpg".
  let e = name.splitFile.ext
  if e.len > 1: e[1 .. ^1].toLowerAscii else: ""

proc extDot(name: string): int =
  ## (where `extOf`'s extension starts -- its '.' --, as `splitFile` finds it; -1: none)
  result = -1
  for i in countdown(name.high, 0):
    if name[i] == '.':
      if result < 0 and i > 0 and name[i - 1] notin {'/', '\\', '.'}: result = i
    elif name[i] in {'/', '\\'}: break
  if result == name.high: result = -1      # ("file.": no extension)

proc extIn(name: string; exts: openArray[string]): bool =
  ## (0.99.16: `extOf(name) in exts`, nothing made -- a details pane asks every frame)
  let dot = extDot(name)
  if dot < 0: return exts.contains("")
  let n = name.len - dot - 1
  for e in exts:
    if e.len == n:
      var same = true
      for k in 0 ..< n:
        if toLowerAscii(name[dot + 1 + k]) != e[k]:
          same = false
          break
      if same: return true

proc extAmong(name, words: string): bool =
  ## (... in a list written as one text, a space between)
  let dot = extDot(name)
  if dot < 0: return false
  let n = name.len - dot - 1
  var i = 0
  while i < words.len:
    var j = i
    while j < words.len and words[j] != ' ': inc j
    if j - i == n:
      var same = true
      for k in 0 ..< n:
        if toLowerAscii(name[dot + 1 + k]) != words[i + k]: (same = false; break)
      if same: return true
    i = j + 1

proc kindOf*(f: FileItem): FileKind =
  ## The kind of a file, by its extension (`fkFolder` for a folder).
  if f.isDir: return fkFolder
  for i in 0 ..< kindsByExt.len:
    if extAmong(f.name, kindsByExt[i][1]): return kindsByExt[i][0]
  fkOther

proc kindIcon*(k: FileKind): Icon =
  ## The 16x16 icon of a kind of file.
  case k
  of fkFolder: icFolder
  of fkText: icText
  of fkCode: icCode
  of fkDocument: icText
  of fkImage: icImage
  of fkAudio: icAudio
  of fkVideo: icVideo
  of fkArchive: icArchive
  of fkApp: icApp
  of fkOther: icFile

proc kindNameEn(f: FileItem; e, up: string): string =
  case kindOf(f)
  of fkText:
    case e
    of "txt": "Text Document"
    of "md", "markdown": "Markdown Document"
    of "log": "Log File"
    else: up & " File"
  of fkCode: up & " Source"
  of fkDocument: up & " Document"
  of fkImage: up & " Image"
  of fkAudio: up & " Audio"
  of fkVideo: up & " Video"
  of fkArchive: up & " Archive"
  of fkApp: (if e == "apk": "Android App" elif e == "exe": "Application" else: up & " File")
  of fkFolder: "File folder"
  of fkOther: (if e.len > 0: up & " File" else: "File")

proc kindName*(f: FileItem): string =
  ## "File folder", "Text Document", "PNG Image", "MP3 Audio"... (in
  ## another language: "$1 Image" and the others looked up, $1 the kind).
  if f.isDir: return tr("File folder")
  let e = extOf(f.name)
  let up = e.toUpperAscii
  result = kindNameEn(f, e, up)
  if uiLanguage() notin ["", "en"]:
    let t = tr(result)
    if t != result: result = t; return
    if up.len > 0 and result.startsWith(up & " "):
      result = tr("$1" & result[up.len .. ^1]).replace("$1", up)

proc mimeType*(name: string): string =
  ## The MIME type of a file name, for handing it to other apps.
  case extOf(name)
  of "txt", "log", "ini", "cfg", "conf", "nim", "c", "h", "py", "sh", "md",
     "markdown":
    "text/plain"           # (more apps take text/plain than text/markdown)
  of "csv": "text/csv"
  of "html", "htm": "text/html"
  of "json": "application/json"
  of "xml": "text/xml"
  of "pdf": "application/pdf"
  of "zip": "application/zip"
  of "apk": "application/vnd.android.package-archive"
  of "png": "image/png"
  of "jpg", "jpeg": "image/jpeg"
  of "gif": "image/gif"
  of "webp": "image/webp"
  of "bmp": "image/bmp"
  of "svg": "image/svg+xml"
  of "mp3": "audio/mpeg"
  of "wav": "audio/wav"
  of "ogg", "opus": "audio/ogg"
  of "m4a", "aac": "audio/mp4"
  of "flac": "audio/flac"
  of "mp4", "m4v": "video/mp4"
  of "mkv": "video/x-matroska"
  of "webm": "video/webm"
  of "3gp": "video/3gpp"
  of "doc": "application/msword"
  of "docx": "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
  of "xls": "application/vnd.ms-excel"
  of "xlsx": "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
  of "ppt": "application/vnd.ms-powerpoint"
  of "pptx": "application/vnd.openxmlformats-officedocument.presentationml.presentation"
  of "odt": "application/vnd.oasis.opendocument.text"
  of "epub": "application/epub+zip"
  else: "*/*"

proc cmpNatural*(a, b: string): int =
  ## Compares names as people read them: case does not matter, and numbers
  ## by their value ("file2" before "file10"). Names that read the same
  ## ("a" and "A", "7" and "007") still get a fixed order.
  var i, j = 0
  while i < a.len and j < b.len:
    let ca = a[i]
    let cb = b[j]
    if ca in Digits and cb in Digits:
      var ea = i
      while ea < a.len and a[ea] in Digits: inc ea
      var eb = j
      while eb < b.len and b[eb] in Digits: inc eb
      var za = i
      while za < ea - 1 and a[za] == '0': inc za     # leading zeros
      var zb = j
      while zb < eb - 1 and b[zb] == '0': inc zb
      if ea - za != eb - zb: return cmp(ea - za, eb - zb)
      for k in 0 ..< ea - za:
        if a[za + k] != b[zb + k]: return cmp(a[za + k], b[zb + k])
      i = ea
      j = eb
    else:
      let la = toLowerAscii(ca)
      let lb = toLowerAscii(cb)
      if la != lb: return cmp(la, lb)
      inc i
      inc j
  result = cmp(a.len - i, b.len - j)
  if result == 0: result = cmp(a, b)

proc sortFiles*(items: var seq[FileItem]; by = byName; descending = false;
                foldersFirst = true) =
  ## Sorts a listing; folders stay before files. Names sort naturally
  ## ("photo 2" before "photo 10").
  var kinds: seq[string]
  if by == byKind:
    kinds = newSeq[string](items.len)
    for i, it in items: kinds[i] = kindName(it).toLowerAscii
  var order = newSeq[int](items.len)
  for i in 0 ..< order.len: order[i] = i
  let all = cast[ptr UncheckedArray[FileItem]](if items.len > 0: addr items[0] else: nil)
  order.sort(proc (x, y: int): int =
    let a = addr all[x]
    let b = addr all[y]
    if foldersFirst and a.isDir != b.isDir: return (if a.isDir: -1 else: 1)
    result = case by
      of byName: cmpNatural(a.name, b.name)
      of bySize: cmp(a.size, b.size)
      of byKind: cmp(kinds[x], kinds[y])
      of byDate: cmp(a.modified, b.modified)
    if result == 0 and by != byName: result = cmpNatural(a.name, b.name)
    if descending: result = -result)
  var sorted = newSeq[FileItem](items.len)
  for i, k in order: sorted[i] = move items[k]
  items = move sorted

proc isPicture*(f: FileItem): bool =
  ## A picture `loadPicture` may read (by its extension; a device or a
  ## pipe is none, whatever it is called, nor a cloud file that is not on
  ## this disk: nothing fetches it for a thumbnail).
  not f.isDir and not f.special and not f.offline and
    (extIn(f.name, ["png", "bmp", "jpg", "jpeg", "gif", "webp", "heic", "heif", "ico"]) or
     pictureReaderFor(f.name) != nil)

proc isTextFile*(f: FileItem): bool =
  ## A file that is text (by its kind or extension): shown as lines.
  not f.isDir and not f.special and not f.offline and (kindOf(f) in {fkText, fkCode} or extIn(f.name,
    ["txt", "log", "ini", "cfg", "conf", "csv", "tsv", "json", "xml", "yml",
     "yaml", "toml", "nim", "nims", "nimble", "sh", "md", "markdown", "html",
     "htm", "css", "js", "ts", "c", "h", "cpp", "py", "java", "kt", "go", "rs"]))

proc isMarkdown*(f: FileItem): bool =
  ## A Markdown file (.md, .markdown).
  not f.isDir and extOf(f.name) in ["md", "markdown"]

proc cleanPath*(p: string): string =
  ## `p` normalized, without a trailing separator ("/" and "C:\" stay).
  result = p.normalizedPath
  while result.len > 1 and result[^1] in {'/', '\\'} and not result.endsWith(":\\"):
    result.setLen(result.len - 1)

# ---- formats ---------------------------------------------------------------------

proc countText*(n: int; what: string; many = ""): string =
  ## 1 -> "1 file", 3 -> "3 files", 1204 -> "1,204 files" (`many`: the
  ## plural when it is not `what` & "s").
  ## In another language (`setUiLanguage`) the word is looked up with its
  ## space (" files").
  insertSep($n, ',') & tr(" " & (if n == 1: what elif many.len > 0: many else: what & "s"))

proc sizeText*(bytes: int64): string =
  ## 532 -> "532 bytes", 1536 -> "1.5 KB", 734003200 -> "700 MB".
  if bytes < 1024: return $bytes & tr(if bytes == 1: " byte" else: " bytes")
  const units = ["KB", "MB", "GB", "TB", "PB"]
  var v = bytes.float / 1024
  var u = 0
  while v >= 1024 and u < units.high:
    v /= 1024
    inc u
  (if v < 10: formatFloat(v, ffDecimal, 1) else: $int(v + 0.5)) & " " & units[u]

proc timeText*(t: Time): string =
  ## The date in `dateStyle` and the time: "27/10/2026 10:04".
  if t.toUnix == 0: return ""
  let d = t.local
  $date(d.year, ord(d.month), d.monthday) & " " & intToStr(d.hour, 2) & ":" &
    intToStr(d.minute, 2)

proc uniqueName*(dir, name: string): string =
  ## `name`, or "name (2).ext", "name (3).ext"... -- the first not in `dir`.
  if not vExists(dir / name): return name
  let (_, base, ext) = splitFile(name)
  var n = 2
  while true:
    let t = base & " (" & $n & ")" & ext
    if not vExists(dir / t): return t
    inc n

proc validName*(name: string): string =
  ## Why `name` cannot be a file name ("" when it can). On Windows also a
  ## device's name (CON, PRN, AUX, NUL, COM1..9, LPT1..9, with an extension
  ## or not), and a dot or a space at the end, which Windows drops.
  if name.strip.len == 0: return "A name cannot be empty."
  if name in [".", ".."]: return "That name is reserved."
  for c in name:
    if c in {'/', '\0'} or (defined(windows) and c in {'\\', ':', '*', '?', '"', '<', '>', '|'}):
      return "A name cannot contain " & (if c == '\0': "NUL" else: $c) & "."
  when defined(windows):
    if name[^1] in {'.', ' '}: return "A name cannot end in a dot or a space."
    let stem = name.split('.')[0].strip.toUpperAscii
    if stem in ["CON", "PRN", "AUX", "NUL"] or
       (stem.len == 4 and stem[0 .. 2] in ["COM", "LPT"] and stem[3] in {'1' .. '9'}):
      return "That name is reserved."

when defined(windows):
  # (outside the proc: the import library is linked at the module's level)
  proc getDiskFreeSpaceExW(dir: WideCString; avail, total, free: ptr int64): int32
    {.stdcall, winapi: "kernel32", importc: "GetDiskFreeSpaceExW".}

proc diskSpace*(path: string): tuple[free, total: int64] =
  ## Free and total bytes of the disk that holds `path` (0, 0 if unknown).
  when defined(windows):
    var a, t, f: int64
    if getDiskFreeSpaceExW(newWideCString(path), addr a, addr t, addr f) != 0:
      result = (a, t)
  else:
    var s: Statvfs
    if statvfs(path.cstring, s) == 0:
      result = (int64(s.f_bavail) * int64(s.f_frsize),
                int64(s.f_blocks) * int64(s.f_frsize))

# ---- the trash -------------------------------------------------------------------
#
# The freedesktop.org trash (Linux, BSD, Android here): files go to
# Trash/files, a Trash/info/NAME.trashinfo says where they came from and
# when. Files on the home disk use ~/.local/share/Trash; files on another
# disk (a USB stick, the phone's shared storage) use DISK/.Trash-UID, so
# nothing is copied across disks. Windows uses the Recycle Bin, macOS
# ~/.Trash.

type
  TrashItem* = object
    ## Something in the trash.
    name*: string            ## its name in the trash
    original*: string        ## where it was
    deleted*: Time           ## when it went to the trash
    isDir*: bool             ## a folder
    size*: int64             ## bytes (folders: 0)
    path*: string            ## where it is now (in the trash)
    info: string             ## its .trashinfo file

proc homeTrash(): string =
  let data = (let x = getEnv("XDG_DATA_HOME"); if x.len > 0: x else: getHomeDir() / ".local" / "share")
  data / "Trash"

when not defined(windows):
  proc deviceOf(path: string): Dev =
    var st: Stat
    var p = path
    while p.len > 0:
      if stat(p.cstring, st) == 0: return st.st_dev
      let up = p.parentDir
      if up == p: break
      p = up
    Dev(0)

  proc mountRoot(path: string): string =
    ## The folder where the disk holding `path` begins.
    let dev = deviceOf(path)
    result = path
    while true:
      let up = result.parentDir
      if up.len == 0 or up == result or deviceOf(up) != dev: return
      result = up

proc usable(trash: string): bool =
  try:
    createDir(trash / "files")
    createDir(trash / "info")
    true
  except CatchableError: false

proc trashFor*(path: string): string =
  ## The trash folder `path` goes to ("" where there is none: Windows): the
  ## home one for the home disk, else one at the top of the disk -- or as
  ## high above `path` as the app may write (phones' shared storage).
  when defined(windows): ""
  elif defined(macosx) or defined(ios): getHomeDir() / ".Trash"
  else:
    let home = homeTrash()
    if deviceOf(path.parentDir) == deviceOf(getHomeDir()) and usable(home): return home
    let mine = ".Trash-" & $getuid()
    var tops: seq[string]
    var a = path.parentDir
    let root = mountRoot(path)
    while a.len > 0:
      tops.insert(a, 0)
      if a == root: break
      let up = a.parentDir
      if up == a: break
      a = up
    for t in tops:
      if usable(t / mine): return t / mine
    ""

proc encodePath(p: string): string =
  for c in p:
    if c in {'a'..'z', 'A'..'Z', '0'..'9', '/', '-', '_', '.', '~'}: result.add c
    else: result.add '%' & toHex(ord(c), 2)

proc decodePath(p: string): string =
  var i = 0
  while i < p.len:
    if p[i] == '%' and i + 2 < p.len:
      try: result.add char(parseHexInt(p[i + 1 .. i + 2]))
      except ValueError: result.add p[i]
      i += 3
    else:
      result.add p[i]
      inc i

when defined(windows):
  # (outside the proc: the import library is linked at the module's level)
  proc shFileOperationW(op: pointer): int32
    {.stdcall, winapi: "shell32", importc: "SHFileOperationW".}

proc moveToTrash*(path: string): string =
  ## Moves `path` (a file or a folder) to the trash; returns the error, or
  ## "" (`trashItems` lists it, `restore` brings it back).
  when defined(windows):
    type SHFILEOPSTRUCTW = object
      hwnd: pointer
      wFunc: uint32
      pFrom, pTo: WideCString
      fFlags: uint16
      fAnyOperationsAborted: int32
      hNameMappings: pointer
      lpszProgressTitle: pointer
    let w = newWideCString(absolutePath(path) & "\0")   # (a list: two NULs)
    var op = SHFILEOPSTRUCTW(wFunc: 3,                    # FO_DELETE
                             fFlags: 0x40 or 0x10 or 0x4 or 0x400)
    op.pFrom = w
    if shFileOperationW(addr op) != 0 or op.fAnyOperationsAborted != 0:
      return "Cannot move " & path.extractFilename & " to the Recycle Bin."
    ""
  else:
    if not fileExists(path) and not dirExists(path) and not symlinkExists(path):
      return path.extractFilename & " is not there."
    let trash = trashFor(path)
    if trash.len == 0: return "There is no trash for " & path.extractFilename & "."
    try:
      createDir(trash / "files")
      createDir(trash / "info")
      let name = uniqueName(trash / "files", path.extractFilename)
      when not (defined(macosx) or defined(ios)):
        writeFile(trash / "info" / name & ".trashinfo",
                  "[Trash Info]\nPath=" & encodePath(absolutePath(path)) &
                  "\nDeletionDate=" & now().format("yyyy-MM-dd'T'HH:mm:ss") & "\n")
      moveFully(path, trash / "files" / name)
      ""
    except CatchableError as e:
      "Cannot move " & path.extractFilename & " to the trash: " & e.msg

proc trashFolders*(): seq[string] =
  ## The trash folders there are: the home one, and those of other disks
  ## (shared storage, SD cards, USB sticks).
  when defined(windows): discard
  elif defined(macosx) or defined(ios): result.add getHomeDir() / ".Trash"
  else:
    result.add homeTrash()
    let mine = ".Trash-" & $getuid()
    for root in ["/storage/emulated/0", "/sdcard"]:
      if dirExists(root / mine) and (root / mine) notin result: result.add root / mine
    for base in ["/storage", "/media" / getEnv("USER"), "/run/media" / getEnv("USER"), "/mnt"]:
      try:
        for kind, p in walkDir(base):
          if kind in {pcDir, pcLinkToDir} and dirExists(p / mine) and (p / mine) notin result:
            result.add p / mine
      except OSError: discard

proc trashItems*(): seq[TrashItem] =
  ## What is in the trash, the most recently deleted first.
  for t in trashFolders():
    try:
      for kind, p in walkDir(t / "files"):
        let name = p.extractFilename
        var it = TrashItem(name: name, path: p, info: t / "info" / name & ".trashinfo",
                           isDir: kind in {pcDir, pcLinkToDir})
        try:
          let fi = getFileInfo(p, followSymlink = false)
          it.size = if it.isDir: 0 else: fi.size
          it.deleted = fi.lastWriteTime
        except OSError: discard
        try:
          for line in lines(it.info):
            if line.startsWith("Path="): it.original = decodePath(line[5 .. ^1])
            elif line.startsWith("DeletionDate="):
              try: it.deleted = parse(line[13 .. ^1], "yyyy-MM-dd'T'HH:mm:ss").toTime
              except CatchableError: discard
        except IOError, OSError: discard
        if it.original.len == 0: it.original = name
        result.add it
    except OSError: discard
  result.sort(proc (a, b: TrashItem): int = cmp(b.deleted, a.deleted))

proc trashAsText*(): seq[string] =
  ## (0.99.54) `trashItems` as text, one an item: what a thread hands over (`later`'s `akTrash`).
  for it in trashItems():
    result.add [it.name, it.path, it.info, it.original, (if it.isDir: "d" else: "f"), $it.size,
                $it.deleted.toUnix].join("\0")

proc trashFromText*(texts: openArray[string]): seq[TrashItem] =
  ## (0.99.54) What `trashAsText` said, items again.
  for t in texts:
    let f = t.split('\0')
    if f.len != 7: continue
    try:
      result.add TrashItem(name: f[0], path: f[1], info: f[2], original: f[3], isDir: f[4] == "d",
                           size: parseBiggestInt(f[5]), deleted: fromUnix(parseBiggestInt(f[6])))
    except ValueError: discard

proc restore*(it: TrashItem): string =
  ## Puts `it` back where it was (beside it, under a new name, when that
  ## name is taken now); returns the error, or "".
  try:
    let dir = it.original.parentDir
    if not dirExists(dir): createDir(dir)
    let target = dir / uniqueName(dir, it.original.extractFilename)
    moveFully(it.path, target)
    if fileExists(it.info): removeFile(it.info)
    ""
  except CatchableError as e:
    "Cannot restore " & it.original.extractFilename & ": " & e.msg

proc deleteForever*(it: TrashItem): string =
  ## Removes `it` from the trash for good.
  try:
    # (a link to a folder is the link alone: removeDir would go through it
    # and delete what is in the folder it leads to)
    if it.isDir and not symlinkExists(it.path): removeDir(it.path) else: removeFile(it.path)
    if fileExists(it.info): removeFile(it.info)
    ""
  except CatchableError as e: e.msg

proc emptyTrash*(): int =
  ## Removes everything in the trash; how many items could not be.
  for it in trashItems():
    if deleteForever(it).len > 0: inc result

# ---- jobs -------------------------------------------------------------------------

type
  JobKind* = enum
    ## What a `FileJob` does (see `newJob`): `jkMeasure` counts the files,
    ## folders and bytes of its sources; `jkTrash` moves them to the trash.
    jkCopy, jkMove, jkDelete, jkZip, jkUnzip, jkMeasure, jkTrash
  FileJobState* = enum
    ## Where a job is: working, waiting for an answer about a name taken
    ## (`conflict`; answer with `resolve`), finished, or cancelled.
    jsRunning, jsAsking, jsDone, jsCancelled
  Conflict* = enum
    ## What to do when a name is already taken: ask, replace the one there,
    ## skip the item, or keep both (the new one renamed, `uniqueName`).
    cfAsk, cfReplace, cfSkip, cfKeepBoth
  StepKind = enum skMkdir, skCopy, skMove, skRemoveFile, skRemoveDir,
                  skZipDir, skZipFile, skUnzip, skTrash
  Step = object
    kind: StepKind
    src, dst: string
    size: int64
    top: bool               ## one of the job's own items (not inside one)
    decision: Conflict
    entry: ZipEntry
    tarEntry: TarEntry      ## (unzip of a tar archive: the entry)
  FileJob* = ref object
    ## A long file operation, done a little at a time by `run`.
    kind*: JobKind               ## what it does
    state*: FileJobState             ## where it is
    sources*: seq[string]        ## the files and folders it works on
    dest*: string                ## target folder (copy, move, unzip) or zip file
    totalBytes*, doneBytes*: int64  ## the bytes to do and done (`progressOf`)
    totalItems*, doneItems*: int    ## the files and folders to do and done
    files*, folders*: int        ## measure: what was found
    current*: string             ## the item being worked on
    errors*: seq[string]         ## what failed, a line each (empty: all went well)
    conflict*: string            ## while asking: the name already there
    onConflict*: Conflict        ## what to do with taken names
    created*: seq[string]        ## the job's results (to select them after)
    moved*: seq[tuple[src, dst: string]]   ## move: where each item went (for undo)
    trashed*: seq[string]        ## trash: what went to the trash
    began*: MonoTime             ## when it started (for its speed)
    verify*: bool                ## copy: each file read back after it is written and compared
                                 ## with what was read (CRC-32); one that differs is removed and
                                 ## named in `errors`. Read from the disk on Linux and Android (the
                                 ## system's cached pages dropped); elsewhere the system may
                                 ## answer from its memory
    verified*: int               ## ... the files read back the same
    journal*: bool               ## copy, move: kept in a journal while it runs, so one cut short
                                 ## -- the app closed, the device off -- can go on
                                 ## (`interruptedJobs`, `resumeJob`)
    resume*: bool                ## going on with a job cut short: a file already there with the
                                 ## same size and date is left as it is, one half copied is copied
                                 ## again, a source already moved is passed by
    parallel*: bool = true       ## copy: many small files at once on worker threads (where there
                                 ## are threads; not with `verify`)
    journalPath: string
    batch: pointer               ## (small files being copied on worker threads)
    batchAt, batchEnd: int
    batchBase: int64
    scan: seq[tuple[src, dst: string]]
    steps: seq[Step]
    at: int
    planned, started: bool
    copying: tuple[open: bool; f, g: File; sum: Hasher]
    checking: tuple[open: bool; f: File; sum: Hasher; want: string]
    zipw: ZipWriter
    zipBase: string
    tarball: Tar            ## (unzip of a tar archive: read whole, its bytes)

proc newJob*(kind: JobKind; sources: openArray[string]; dest = "";
             onConflict = cfAsk): FileJob =
  ## A job; call `run` every frame until its `state` is not `jsRunning`
  ## (`jsAsking`: answer with `resolve`). Copy and move put the `sources`
  ## into the folder `dest`; zip writes the archive `dest`; unzip extracts
  ## the archive `sources[0]` -- a zip, or a tar (.tar, .tar.gz, .tgz) --
  ## into the folder `dest`.
  FileJob(kind: kind, sources: @sources, dest: dest, onConflict: onConflict)

proc progressOf*(j: FileJob): float =
  ## How much of the job is done, 0.0 .. 1.0: by its bytes, else by its
  ## items (0 while nothing is known).
  if j.totalBytes > 0: min(1.0, j.doneBytes.float / j.totalBytes.float)
  elif j.totalItems > 0: j.doneItems / j.totalItems
  else: 0.0

proc closeCopy(j: FileJob; removePartial: bool) =
  if j.checking.open:
    j.checking.f.close()
    j.checking.open = false
  if j.copying.open:
    j.copying.f.close()
    j.copying.g.close()
    j.copying.open = false
    if removePartial and j.at < j.steps.len:
      try: removeFile(j.steps[j.at].dst) except OSError: discard

proc stopBatch(j: FileJob)
proc endJournal(j: FileJob)

proc cancel*(j: FileJob) =
  ## Stops the job; a half-copied file is removed.
  j.stopBatch()
  j.closeCopy(true)
  j.endJournal()
  j.state = jsCancelled

proc resolve*(j: FileJob; choice: Conflict; forAll = false) =
  ## Answers the question about `j.conflict`: replace it, skip this item,
  ## or keep both (the new one gets "name (2)"); `forAll` for the rest too.
  if j.state != jsAsking: return
  if forAll: j.onConflict = choice
  if j.at < j.steps.len: j.steps[j.at].decision = choice
  j.conflict = ""
  j.state = jsRunning

proc isRealDir(p: string): bool = vIsDir(p)

proc fileSize(p: string): int64 = vSize(p)

const notAFile = "a device, a pipe or a socket, not a file -- left as it is (reading one may never end)"

proc plan(j: FileJob; deadline: MonoTime): bool =
  ## Lists the steps; reads folders a few at a time. True when complete.
  if not j.started:
    j.started = true
    case j.kind
    of jkUnzip:
      try:
        if isTarName(j.sources[0]):
          # (a tar: read whole once, then a file each step; links and
          # devices left out)
          j.tarball = readTar(j.sources[0])
          for e in j.tarball.entries:
            if e.isLink: continue
            let t = safeTarget(j.dest, e.name)
            let top = '/' notin e.name.strip(chars = {'/'})
            j.steps.add Step(kind: skUnzip, src: e.name, dst: t, size: e.size,
                             entry: ZipEntry(name: e.name, size: int(e.size), time: e.time, isDir: e.isDir),
                             tarEntry: e, top: top)
            j.totalBytes += e.size
          j.totalItems = j.steps.len
          return true
        for e in zipEntries(j.sources[0]):
          let t = safeTarget(j.dest, e.name)
          let top = '/' notin e.name.strip(chars = {'/'})
          j.steps.add Step(kind: skUnzip, src: e.name, dst: t, size: e.size,
                           entry: e, top: top)
          j.totalBytes += e.size
      except CatchableError as e:
        j.errors.add e.msg
      j.totalItems = j.steps.len
      return true
    of jkZip:
      j.zipBase = if j.sources.len > 0: j.sources[0].parentDir else: ""
    of jkTrash:
      for s in j.sources:
        j.steps.add Step(kind: skTrash, src: s, size: 1, top: true)
        j.totalBytes += 1
      j.totalItems = j.steps.len
      return true
    else: discard
    for s in j.sources:
      let dir = isRealDir(s)
      # (a device, a pipe, a socket: not copied, zipped or moved -- reading one may never end,
      # /dev/zero, or wait for ever, a FIFO with no one writing; said, the rest done)
      if not dir and j.kind in {jkCopy, jkMove, jkZip} and specialFile(s):
        j.errors.add s.extractFilename & ": " & notAFile
        continue
      case j.kind
      of jkCopy:
        if dir and (j.dest == s or j.dest.startsWith(s & DirSep)):
          j.errors.add "Cannot copy " & s.extractFilename & " into itself."
          continue
        var t = j.dest / s.extractFilename
        if t == s:                     # into its own folder: a copy beside it
          t = j.dest / uniqueName(j.dest, s.extractFilename)
        if dir:
          j.steps.add Step(kind: skMkdir, src: s, dst: t, top: true)
          j.scan.add (s, t)
          inc j.folders
        else:
          let n = fileSize(s)
          j.steps.add Step(kind: skCopy, src: s, dst: t, size: n, top: true)
          j.totalBytes += n
          inc j.files
      of jkMove:
        let t = j.dest / s.extractFilename
        if t == s: continue
        if dir and j.dest.startsWith(s & DirSep):
          j.errors.add "Cannot move " & s.extractFilename & " into itself."
          continue
        j.steps.add Step(kind: skMove, src: s, dst: t, size: 1, top: true)
        j.totalBytes += 1
      of jkDelete, jkMeasure, jkZip:
        if dir:
          if j.kind == jkZip:
            j.steps.add Step(kind: skZipDir, src: s, top: true)
          j.scan.add (s, "")
          inc j.folders
        else:
          let n = fileSize(s)
          if j.kind == jkDelete:
            j.steps.add Step(kind: skRemoveFile, src: s, size: n, top: true)
          elif j.kind == jkZip:
            j.steps.add Step(kind: skZipFile, src: s, size: n, top: true)
          j.totalBytes += n
          inc j.files
      of jkUnzip, jkTrash: discard
  var dirsToRemove: seq[string]
  while j.scan.len > 0:
    let (dir, dst) = j.scan.pop()
    j.current = dir.extractFilename
    try:
      for (kind, p) in vWalk(dir):
        let t = if dst.len > 0: dst / p.extractFilename else: ""
        if kind == pcDir:                # links to folders are not followed
          inc j.folders
          j.scan.add (p, t)
          case j.kind
          of jkCopy: j.steps.add Step(kind: skMkdir, src: p, dst: t)
          of jkZip: j.steps.add Step(kind: skZipDir, src: p)
          else: discard
        else:
          if j.kind in {jkCopy, jkZip} and specialFile(p):
            j.errors.add p.extractFilename & ": " & notAFile
            continue
          let n = if kind == pcFile: fileSize(p) else: 0
          inc j.files
          j.totalBytes += n
          case j.kind
          of jkCopy: j.steps.add Step(kind: skCopy, src: p, dst: t, size: n)
          of jkDelete: j.steps.add Step(kind: skRemoveFile, src: p, size: n)
          of jkZip: j.steps.add Step(kind: skZipFile, src: p, size: n)
          else: discard
    except OSError as e:
      j.errors.add dir & ": " & e.msg
    if getMonoTime() > deadline: return false
  if j.kind == jkDelete:
    # the folders last, the deepest first
    var dirs: seq[string]
    for s in j.sources:
      if isRealDir(s): dirs.add s
    var i = 0
    while i < dirs.len:
      try:
        for (kind, p) in vWalk(dirs[i]):
          if kind == pcDir: dirs.add p
      except OSError: discard
      inc i
    dirs.sort(proc (a, b: string): int = cmp(b.len, a.len))
    for d in dirs:
      j.steps.add Step(kind: skRemoveDir, src: d, top: d in j.sources)
  j.totalItems = j.steps.len
  true

when (defined(linux) or defined(android)) and not defined(wasm):
  from std/posix import posix_fadvise, fsync, POSIX_FADV_DONTNEED, O_RDONLY, Off
  proc cOpen(path: cstring; flags: cint): cint {.importc: "open", header: "<fcntl.h>", varargs.}
  proc cClose(fd: cint): cint {.importc: "close", header: "<unistd.h>".}

proc dropCached(path: string) =
  ## (a file just written, out of the system's memory: read back, it is read from the disk --
  ## Linux, Android; elsewhere the system may still answer from its memory)
  when (defined(linux) or defined(android)) and not defined(wasm):
    if isDocPath(path): return
    let fd = cOpen(path.cstring, O_RDONLY)
    if fd < 0: return
    discard fsync(fd)                        # (written out first: what is not cannot be dropped)
    discard posix_fadvise(fd, Off(0), Off(0), POSIX_FADV_DONTNEED)
    discard cClose(fd)
  else: discard

proc checkChunks(j: FileJob; s: Step; deadline: MonoTime): bool =
  ## (`verify`) Reads the copy back 1 MB at a time -- from the disk, its cached pages dropped first
  ## (Linux, Android) --; true when it read the same. One that differs is removed and raises.
  if not j.checking.open:
    dropCached(s.dst)
    j.checking.f = vOpen(s.dst, fmRead)
    j.checking.open = true
    j.checking.sum = initHasher({hkCrc32})
  var buf = newString(1 shl 20)
  while true:
    let n = j.checking.f.readBuffer(addr buf[0], buf.len)
    if n > 0: j.checking.sum.update(cast[ptr UncheckedArray[byte]](addr buf[0]), n)
    if n < buf.len:
      j.checking.f.close()
      j.checking.open = false
      if j.checking.sum.finish()[hkCrc32] != j.checking.want:
        try: vRemoveFile(s.dst) except CatchableError: discard
        raise newException(IOError, "the copy read back differently (removed)")
      inc j.verified
      return true
    if getMonoTime() > deadline: return false

proc copyChunks(j: FileJob; s: Step; deadline: MonoTime): bool =
  ## Copies a file 1 MB at a time; true when it is complete (and, with `verify`, read back the
  ## same).
  if j.checking.open: return checkChunks(j, s, deadline)
  if not j.copying.open:
    j.copying.f = vOpen(s.src, fmRead)
    try:
      j.copying.g = vOpen(s.dst, fmWrite)
    except IOError:
      j.copying.f.close()
      raise newException(IOError, "cannot write " & s.dst)
    j.copying.open = true
    if j.verify: j.copying.sum = initHasher({hkCrc32})
  var buf = newString(1 shl 20)
  while true:
    let n = j.copying.f.readBuffer(addr buf[0], buf.len)
    if n > 0 and j.copying.g.writeBuffer(addr buf[0], n) != n:
      raise newException(IOError, "the disk is full")
    if j.verify and n > 0: j.copying.sum.update(cast[ptr UncheckedArray[byte]](addr buf[0]), n)
    j.doneBytes += n
    if n < buf.len:
      flushFully(j.copying.g)                 # (the last words too: a full disk says it here)
      j.closeCopy(false)
      try:
        setLastModificationTime(s.dst, getLastModificationTime(s.src))
        setFilePermissions(s.dst, getFilePermissions(s.src))
      except OSError: discard
      if j.verify:
        j.checking.want = j.copying.sum.finish()[hkCrc32]
        return checkChunks(j, s, deadline)
      return true
    if getMonoTime() > deadline: return false

proc taken(p: string): bool = vExists(p)

# ---- many small files at once ------------------------------------------------------

when compileOption("threads") and not defined(wasm):
  type
    SmallItem = object
      src, dst: cstring
      size: int64
      failed: bool
      err: array[160, char]
    SmallBatch = object
      items: ptr UncheckedArray[SmallItem]
      n, workers: int
      next, finished: int
      bytes: int64
      stop: bool
      ths: array[8, Thread[ptr SmallBatch]]

  proc copySmall(src, dst: string; buf: var string) =
    var f, g: File
    if not open(f, src, fmRead): raise newException(IOError, "cannot read it")
    try:
      if not open(g, dst, fmWrite): raise newException(IOError, "cannot write " & dst)
      try:
        while true:
          let n = f.readBuffer(addr buf[0], buf.len)
          if n > 0 and g.writeBuffer(addr buf[0], n) != n:
            raise newException(IOError, "the disk is full")
          if n < buf.len: break
      except CatchableError:
        g.close()
        raise
      closeFully(g)
    finally: f.close()
    try:
      setLastModificationTime(dst, getLastModificationTime(src))
      setFilePermissions(dst, getFilePermissions(src))
    except OSError: discard

  proc smallWork(b: ptr SmallBatch) {.thread.} =
    var buf = newString(1 shl 18)
    while not atomicLoadN(addr b.stop, ATOMIC_ACQUIRE):
      let i = atomicFetchAdd(addr b.next, 1, ATOMIC_ACQ_REL)
      if i >= b.n: break
      let it = addr b.items[i]
      try:
        copySmall($it.src, $it.dst, buf)
      except CatchableError as e:
        it.failed = true
        let m = min(e.msg.len, it.err.len - 1)
        for k in 0 ..< m: it.err[k] = e.msg[k]
        it.err[m] = '\0'
        try: removeFile($it.dst) except CatchableError: discard
      discard atomicFetchAdd(addr b.bytes, it.size, ATOMIC_ACQ_REL)
      discard atomicFetchAdd(addr b.finished, 1, ATOMIC_ACQ_REL)

  proc freeBatch(b: ptr SmallBatch) =
    for i in 0 ..< b.n:
      deallocShared(b.items[i].src)
      deallocShared(b.items[i].dst)
    deallocShared(b.items)
    freeShared(b)

  proc sharedC(s: string): cstring =
    let p = cast[cstring](allocShared0(s.len + 1))
    if s.len > 0: copyMem(p, unsafeAddr s[0], s.len)
    p

const
  SmallFile = 1 shl 20          ## (a file this small or smaller goes in a batch)
  BatchMin = 8                  ## (fewer small files in a row: one at a time)

proc startBatch(j: FileJob): bool =
  ## (small files from `at` on -- and the folders they go in -- copied on worker threads: true
  ## when a batch was started)
  when compileOption("threads") and not defined(wasm):
    if not j.parallel or j.verify or j.kind != jkCopy or j.batch != nil: return false
    var k = j.at
    var files = 0
    var bytes = 0'i64
    while k < j.steps.len and files < 512 and bytes < 64 shl 20:
      let s = j.steps[k]
      if s.kind == skMkdir and not isDocPath(s.dst): discard
      elif s.kind == skCopy and s.size <= SmallFile and not isDocPath(s.src) and
           not isDocPath(s.dst) and not taken(s.dst):
        inc files
        bytes += s.size
      else: break
      inc k
    if files < BatchMin: return false
    # the folders first, here, in order; then the files on the workers
    let b = createShared(SmallBatch)
    b.items = cast[ptr UncheckedArray[SmallItem]](allocShared0(files * sizeof(SmallItem)))
    var n = 0
    for i in j.at ..< k:
      let s = j.steps[i]
      if s.kind == skMkdir:
        try:
          vMkdir(s.dst)
          copyFileTags(s.src, s.dst)
          if s.top: j.created.add s.dst
        except CatchableError as e: j.errors.add s.src.extractFilename & ": " & e.msg
      else:
        b.items[n] = SmallItem(src: sharedC(s.src), dst: sharedC(s.dst), size: s.size)
        inc n
    b.n = n
    b.workers = clamp(countProcessors(), 2, 8)
    var started = 0
    # (none at all is worth waiting for: the copying would be done here)
    while started < b.workers and startThread(b.ths[started], smallWork, b, wait = started == 0): inc started
    b.workers = started
    if started == 0: smallWork(b)                # (0.99.59: no thread to be had: here, now)
    j.batch = b
    j.batchAt = j.at
    j.batchEnd = k
    j.batchBase = j.doneBytes
    j.current = j.steps[k - 1].src.extractFilename   # (the last of them: where it is going)
    true
  else: false

proc pollBatch(j: FileJob; deadline: MonoTime): bool =
  ## (the batch running: waits for it until `deadline`; true when it ended and its results are in)
  when compileOption("threads") and not defined(wasm):
    let b = cast[ptr SmallBatch](j.batch)
    while true:
      j.doneBytes = j.batchBase + atomicLoadN(addr b.bytes, ATOMIC_ACQUIRE)
      if atomicLoadN(addr b.finished, ATOMIC_ACQUIRE) >= b.n: break
      if getMonoTime() > deadline: return false
      sleep(1)
    for w in 0 ..< b.workers: joinThread(b.ths[w])
    var n = 0
    for i in j.batchAt ..< j.batchEnd:
      let s = j.steps[i]
      if s.kind == skCopy:
        let it = addr b.items[n]
        inc n
        if it.failed:
          var m = ""
          for c in it.err:
            if c == '\0': break
            m.add c
          j.errors.add s.src.extractFilename & ": " & m
        else:
          copyFileTags(s.src, s.dst)
          if s.top: j.created.add s.dst
      inc j.doneItems
    freeBatch(b)
    j.batch = nil
    j.at = j.batchEnd
    true
  else: true

proc stopBatch(j: FileJob) =
  when compileOption("threads") and not defined(wasm):
    if j.batch == nil: return
    let b = cast[ptr SmallBatch](j.batch)
    atomicStoreN(addr b.stop, true, ATOMIC_RELEASE)
    for w in 0 ..< b.workers: joinThread(b.ths[w])
    freeBatch(b)
    j.batch = nil

# ---- a journal, for a job cut short --------------------------------------------------

proc journalDir(): string = dataDir("retroui") / "jobs"

proc startJournal(j: FileJob) =
  if not j.journal or j.kind notin {jkCopy, jkMove} or j.journalPath.len > 0: return
  var s = "kind\t" & $j.kind & "\ndest\t" & j.dest & "\n"
  for x in j.sources: s.add "source\t" & x & "\n"
  try:
    createDir(journalDir())
    j.journalPath = journalDir() / ($getTime().toUnix & "-" & $(cast[uint](j) mod 1_000_000) & ".job")
    writeWhole(j.journalPath, s)
  except CatchableError: j.journalPath = ""

proc endJournal(j: FileJob) =
  if j.journalPath.len > 0:
    try: removeFile(j.journalPath) except CatchableError: discard
    j.journalPath = ""

type InterruptedJob* = object
  ## A copy or a move cut short (`interruptedJobs`): what it was doing.
  kind*: JobKind
  sources*: seq[string]
  dest*: string
  started*: Time                 ## when it started
  file: string

proc interruptedJobs*(): seq[InterruptedJob] =
  ## The copies and moves with `journal` that were cut short -- the app closed or killed, the
  ## device off -- the oldest first; `resumeJob` goes on with one, `forgetJob` lets it go. Ask
  ## it as the app starts (a job running now is in it too).
  try:
    for k, f in walkDir(journalDir()):          # (no glob: Android before 9 has none)
      if k != pcFile or not f.endsWith(".job"): continue
      var ij = InterruptedJob(file: f)
      for l in lines(f):
        let t = l.find('\t')
        if t < 0: continue
        let v = l[t + 1 .. ^1]
        case l[0 ..< t]
        of "kind": ij.kind = (if v == $jkMove: jkMove else: jkCopy)
        of "dest": ij.dest = v
        of "source": ij.sources.add v
        else: discard
      try: ij.started = getLastModificationTime(f) except OSError: discard
      if ij.dest.len > 0 and ij.sources.len > 0: result.add ij
  except CatchableError: discard
  result.sort(proc (a, b: InterruptedJob): int = cmp(a.started, b.started))

proc forgetJob*(ij: InterruptedJob) =
  ## Lets a job cut short go: it is no longer in `interruptedJobs`.
  try: removeFile(ij.file) except CatchableError: discard

proc resumeJob*(ij: InterruptedJob): FileJob =
  ## A job going on with `ij` (`resume`): what was copied whole is left, the rest done; it keeps
  ## a journal of its own.
  forgetJob(ij)
  result = newJob(ij.kind, ij.sources, ij.dest, onConflict = cfAsk)
  result.resume = true
  result.journal = true

proc sameCopy(src, dst: string): bool =
  ## (`dst` is a whole copy of `src`: its size and its date)
  try: vSize(src) == vSize(dst) and abs((vModTime(src) - vModTime(dst)).inSeconds) <= 2
  except CatchableError: false

proc run*(j: FileJob; budgetMs = 12) =
  ## Works on `j` for about `budgetMs` milliseconds.
  if j.state != jsRunning: return
  let deadline = getMonoTime() + initDuration(milliseconds = budgetMs)
  if j.began == MonoTime(): j.began = getMonoTime()
  if not j.planned:
    j.startJournal()
    j.planned = plan(j, deadline)
    if not j.planned: return
    if j.kind == jkMeasure:
      j.state = jsDone
      return
  while j.at < j.steps.len:
    if j.batch != nil:
      if not pollBatch(j, deadline): return
      continue
    if not j.copying.open and not j.checking.open and startBatch(j):
      continue
    var s = j.steps[j.at]
    j.current = s.src.extractFilename
    # going on with a job cut short: a whole copy stays, a half one is made again
    if j.resume and s.kind == skCopy and not j.copying.open and not j.checking.open and taken(s.dst):
      if sameCopy(s.src, s.dst):
        j.doneBytes += s.size
        inc j.doneItems
        inc j.at
        continue
      s.decision = cfReplace
      j.steps[j.at].decision = cfReplace
    if j.resume and s.kind == skMove and not vExists(s.src):
      j.doneBytes += s.size
      inc j.doneItems
      inc j.at
      continue
    # a name that is taken: ask, or do what was decided
    if s.kind in {skCopy, skMove, skUnzip} and s.dst.len > 0 and taken(s.dst) and
       not (s.kind == skUnzip and s.entry.isDir) and
       not j.copying.open and not j.checking.open:   # (going on with a file begun before)
      var d = if s.decision != cfAsk: s.decision else: j.onConflict
      if d == cfAsk:
        j.state = jsAsking
        j.conflict = s.dst.extractFilename
        return
      case d
      of cfSkip:
        j.doneBytes += s.size
        inc j.doneItems
        inc j.at
        continue
      of cfKeepBoth:
        let t = s.dst.parentDir / uniqueName(s.dst.parentDir, s.dst.extractFilename)
        # what goes inside a copied folder follows it to its new name
        for k in j.at + 1 ..< j.steps.len:
          if j.steps[k].dst.startsWith(s.dst & DirSep):
            j.steps[k].dst = t & j.steps[k].dst[s.dst.len .. ^1]
        s.dst = t
        j.steps[j.at].dst = t
      of cfReplace, cfAsk: discard
    try:
      case s.kind
      of skMkdir:
        vMkdir(s.dst)
        if j.kind == jkCopy: copyFileTags(s.src, s.dst)
        if s.top: j.created.add s.dst
      of skCopy:
        if vIsDir(s.dst): raise newException(IOError, "a folder has that name")
        if not copyChunks(j, s, deadline): return
        copyFileTags(s.src, s.dst)
        if s.top: j.created.add s.dst
      of skMove:
        if taken(s.dst):
          let srcDir = isRealDir(s.src)
          if srcDir != isRealDir(s.dst):
            raise newException(IOError, "a " & (if srcDir: "file" else: "folder") &
                               " has that name")
          if not srcDir: vRemoveFile(s.dst)
        if isRealDir(s.src) and vIsDir(s.dst):
          # into an existing folder: copy over it, then remove the source
          let sub = newJob(jkCopy, [s.src], s.dst.parentDir, cfReplace)
          while sub.state == jsRunning: sub.run(1000)
          if sub.errors.len > 0: j.errors.add sub.errors
          else: vRemoveDir(s.src)
        else: vMove(s.src, s.dst)         # (copies across disks and apps)
        moveFileTags(s.src, s.dst)
        j.doneBytes += 1
        j.created.add s.dst
        j.moved.add (s.src, s.dst)
      of skTrash:
        let err = moveToTrash(s.src)
        if err.len > 0: raise newException(IOError, err)
        j.doneBytes += 1
        j.trashed.add s.src
      of skRemoveFile:
        vRemoveFile(s.src)
        j.doneBytes += s.size
      of skRemoveDir:
        vRemoveDir(s.src)
      of skZipDir:
        j.zipw.addDir(s.src.relativePath(j.zipBase).replace('\\', '/'),
                      vModTime(s.src))
      of skZipFile:
        j.zipw.addFile(s.src.relativePath(j.zipBase).replace('\\', '/'),
                       vReadFile(s.src), vModTime(s.src))
        j.doneBytes += s.size
      of skUnzip:
        if not staysInside(j.dest, s.dst):
          raise newException(IOError, "a link on the way, out of the folder -- left out")
        if s.entry.isDir: vMkdir(s.dst)
        else:                            # straight to the name decided on
          vMkdir(s.dst.parentDir)
          vWriteFile(s.dst, if s.tarEntry.name.len > 0: j.tarball.fileOf(s.tarEntry)
                            else: readEntry(j.sources[0], s.entry))
          try: setLastModificationTime(s.dst, s.entry.time) except OSError: discard
        j.doneBytes += s.size
        if s.top: j.created.add s.dst
    except CatchableError as e:
      j.closeCopy(true)
      j.errors.add s.src.extractFilename & ": " & e.msg
    inc j.at
    inc j.doneItems
    if getMonoTime() > deadline: return
  if j.kind == jkZip:
    try:
      vWriteFile(j.dest, j.zipw.finish())
      j.created.add j.dest
    except CatchableError as e: j.errors.add e.msg
  j.current = ""
  j.tarball = Tar()            # (its bytes let go)
  j.endJournal()
  j.state = jsDone

proc bytesPerSecond*(j: FileJob): float =
  ## How fast it goes (0 until it has run a moment).
  let s = (getMonoTime() - j.began).inMilliseconds.float / 1000
  if j.began == MonoTime() or s < 0.3: 0.0 else: j.doneBytes.float / s

proc secondsLeft*(j: FileJob): int =
  ## About how long it still takes (-1: not known yet).
  let bps = j.bytesPerSecond
  if bps <= 0 or j.totalBytes <= j.doneBytes: -1
  else: int((j.totalBytes - j.doneBytes).float / bps + 0.5)

proc runAll*(j: FileJob) =
  ## Finishes `j` at once (taken names follow `onConflict`; cfAsk skips).
  if j.onConflict == cfAsk: j.onConflict = cfSkip
  while j.state == jsRunning: j.run(1000)

# ---- undo ------------------------------------------------------------------------

type
  UndoKind* = enum
    ## What an `UndoStep` takes back.
    ukRename        ## `pairs`: old -> new name
    ukMove          ## `pairs`: where from -> where to
    ukCopy          ## `paths`: the copies made
    ukCreate        ## `paths`: the folders or files made
    ukTrash         ## `paths`: what went to the trash (where it was)
  UndoStep* = object
    ## One thing done to files that can be taken back.
    kind*: UndoKind                     ## what was done
    what*: string                       ## "Rename notes.txt", for the menu
    pairs*: seq[tuple[src, dst: string]]  ## renames and moves: each path before and after
    paths*: seq[string]                 ## copies, new items, what went to the trash

var undoSteps: seq[UndoStep]

proc remember*(step: UndoStep) =
  ## Keeps `step` so `undo` can take it back (the last 50 are kept).
  if step.pairs.len == 0 and step.paths.len == 0: return
  undoSteps.add step
  if undoSteps.len > 50: undoSteps.delete(0)

proc remember*(j: FileJob) =
  ## Keeps what a finished job did (copy, move, trash) for `undo`.
  case j.kind
  of jkMove:
    remember UndoStep(kind: ukMove, pairs: j.moved,
                      what: "Move " & (if j.moved.len == 1: j.moved[0].src.extractFilename
                                       else: $j.moved.len & " items"))
  of jkCopy:
    remember UndoStep(kind: ukCopy, paths: j.created,
                      what: "Copy " & (if j.created.len == 1: j.created[0].extractFilename
                                       else: $j.created.len & " items"))
  of jkTrash:
    remember UndoStep(kind: ukTrash, paths: j.trashed,
                      what: "Delete " & (if j.trashed.len == 1: j.trashed[0].extractFilename
                                         else: $j.trashed.len & " items"))
  of jkZip, jkUnzip:
    remember UndoStep(kind: ukCopy, paths: j.created, what: "Make " &
                      (if j.created.len == 1: j.created[0].extractFilename
                       else: $j.created.len & " items"))
  else: discard

proc canUndo*(): bool = undoSteps.len > 0
  ## There is a file operation to undo (see `undoLabel`).
var
  undoLabelKept: string
  undoLabelOf: Hash = 1

proc undoLabel*(): lent string =
  ## "Undo Rename notes.txt" ("Undo" when there is nothing). (0.99.20) Made when the last step or
  ## the language changed, given as it is kept: a menu or a tip that shows it every frame makes
  ## nothing.
  let k = hash(undoSteps.len) !& (if undoSteps.len > 0: hash(undoSteps[^1].what) else: 0) !&
          hash(uiLanguageGeneration())
  if k != undoLabelOf:
    undoLabelOf = k
    undoLabelKept = if undoSteps.len == 0: tr("Undo") else: tr("Undo ") & undoSteps[^1].what
  undoLabelKept

proc undo*(): tuple[error: string; touched: seq[string]] =
  ## Takes back the last step: names back, moves back, copies and new items
  ## to the trash, deleted items out of it. `touched`: the folders that
  ## changed (to list again).
  if undoSteps.len == 0: return
  let step = undoSteps.pop()
  var errors: seq[string]
  case step.kind
  of ukRename, ukMove:
    for i in countdown(step.pairs.high, 0):
      let (src, dst) = step.pairs[i]
      try:
        if vExists(src):
          errors.add src.extractFilename & " is there again"
        else: vMove(dst, src)
        result.touched.add src.parentDir
        result.touched.add dst.parentDir
      except CatchableError as e: errors.add e.msg
  of ukCopy, ukCreate:
    for p in step.paths:
      if isDocPath(p):                     # (another app's folder: no trash)
        try:
          if vIsDir(p): vRemoveDir(p) else: vRemoveFile(p)
        except CatchableError as e: errors.add e.msg
      else:
        let err = moveToTrash(p)
        if err.len > 0: errors.add err
      result.touched.add p.parentDir
  of ukTrash:
    let items = trashItems()
    for p in step.paths:
      var found = false
      for it in items:                     # (the most recent first)
        if it.original == p:
          let err = restore(it)
          if err.len > 0: errors.add err
          found = true
          break
      if not found: errors.add p.extractFilename & " is not in the trash"
      result.touched.add p.parentDir
  result.error = errors.join("\n")

# ---- shortcuts: Explorer's Paste Shortcut --------------------------------------------------

proc fileUrl(path: string): string =
  ## (a Windows path as a file:// address, the letters other than a plain
  ## few written %XX)
  result = "file:///"
  for c in path.replace('\\', '/'):
    if c in {'A'..'Z', 'a'..'z', '0'..'9', '/', ':', '.', '-', '_', '~'}: result.add c
    else: result.add '%' & toHex(ord(c), 2)

proc linkTarget*(path: string): string =
  ## Where the symbolic link `path` leads, as the link says it (not made
  ## absolute); "" when it is no link or cannot be read -- it never raises.
  ## (Nim's `expandSymlink` raises there with its string already made,
  ## which Nim 2.2 then never frees: once for every process Retro Task
  ## Manager could not look into.)
  when defined(windows):
    result = expandSymlink(path)       # (there: the path itself, no raise)
  else:
    var buf = newString(256)
    while true:
      let n = posix.readlink(path.cstring, buf.cstring, buf.len)
      if n < 0: break
      if n < buf.len:
        buf.setLen(n)
        result = move buf
        break
      buf.setLen(buf.len * 2)

proc shortcutTarget*(path: string): string =
  ## Where a shortcut leads -- a symbolic link's target, a Windows Internet
  ## shortcut's (".url") file:// address as a path -- "" when `path` is
  ## not one.
  if symlinkExists(path):
    let t = linkTarget(path)
    if t.len == 0: return ""
    return if t.isAbsolute: t else: path.parentDir / t
  if path.toLowerAscii.endsWith(".url") and fileExists(path):
    try:
      for line in readFile(path).splitLines:
        let l = line.strip
        if l.toLowerAscii.startsWith("url=file:///"):
          var p = ""
          var i = 12
          let u = l
          while i < u.len:
            if u[i] == '%' and i + 2 < u.len:
              try: p.add char(parseHexInt(u[i + 1 .. i + 2]))
              except ValueError: p.add u[i]
              i += 3
            else:
              p.add u[i]
              inc i
          return (when defined(windows): p.replace('/', '\\') else: "/" & p)
    except IOError, OSError: discard
  ""

proc makeShortcuts*(paths: openArray[string]; dir: string): tuple[made: seq[string]; error: string] =
  ## A shortcut in `dir` to each of `paths` -- Explorer's Paste Shortcut --
  ## named "Shortcut to" its name (a second one "(2)"...): a symbolic link
  ## on Linux, macOS, the BSDs and Termux; on Windows an Internet shortcut
  ## (".url", a file:// address), which Explorer opens as well. `made`: the
  ## shortcuts made (Edit > Undo takes them back: `remember`); `error`:
  ## the ones that could not be (a phone's shared storage, another app's
  ## folder, have no links).
  var errors: seq[string]
  for p in paths:
    let name = p.extractFilename
    if name.len == 0: continue
    if isDocPath(dir) or isDocPath(p):
      errors.add name & ": " & tr("another app's folder holds no shortcuts")
      continue
    try:
      when defined(windows):
        let at = dir / uniqueName(dir, tr("Shortcut to ") & name & ".url")
        writeFile(at, "[InternetShortcut]\r\nURL=" & fileUrl(absolutePath(p)) & "\r\n")
      else:
        let at = dir / uniqueName(dir, tr("Shortcut to ") & name)
        createSymlink(absolutePath(p), at)
      result.made.add at
    except CatchableError as e:
      errors.add name & ": " & e.msg
  result.error = errors.join("\n")
  if result.made.len > 0:
    remember UndoStep(kind: ukCreate, paths: result.made,
                      what: tr("Paste Shortcut"))

# ---- a folder watched -----------------------------------------------------------------------------

type
  FileChangeKind* = enum
    ## What happened to a file in a folder watched (`changes`).
    fcCreated = "created"    ## it is new (a file renamed: removed, then created)
    fcChanged = "changed"    ## its contents or size changed
    fcRemoved = "removed"    ## it is gone
  FileChange* = object
    kind*: FileChangeKind
    path*: string            ## the file's whole path
  FolderWatch* = ref object
    ## A folder whose files are compared now and then (`watchFolder`).
    root: string
    recursive: bool
    every: int               ## (ms between looks)
    lookedAt: int
    started: bool
    seen: seq[tuple[path: string; size: int64; stamp: int64]]

const WatchMost = 8192
  ## (no more files than this are watched in one folder tree)

proc watchFolder*(path: string; recursive = false; everyMs = 1000): FolderWatch =
  ## Watches the files of the folder `path` (and of the folders in it,
  ## `recursive`): `changes` tells what was made, changed or removed. It
  ## looks every `everyMs` (one second), comparing sizes and times -- the
  ## same on every system and over a network share -- at most 8192 files.
  FolderWatch(root: path, recursive: recursive, every: max(100, everyMs))

proc look(w: FolderWatch): seq[tuple[path: string; size: int64; stamp: int64]] =
  ## (the files now, sorted by path)
  var stack = @[w.root]
  while stack.len > 0 and result.len < WatchMost:
    let dir = stack.pop()
    for kind, p in walkDir(dir):
      if result.len >= WatchMost: break
      case kind
      of pcFile, pcLinkToFile:
        try:
          let i = getFileInfo(p)
          result.add (p, int64(i.size), i.lastWriteTime.toUnix * 1_000_000_000 +
                                        int64(i.lastWriteTime.nanosecond))
        except OSError: discard
      of pcDir:
        if w.recursive: stack.add p
      else: discard
  result.sort(proc (a, b: auto): int = cmp(a.path, b.path))

proc changes*(w: FolderWatch): seq[FileChange] =
  ## What changed in the folder since the last time this was asked (nothing
  ## the first time: what is there then is where it starts). Call it every
  ## frame: it looks at the files only every `everyMs`, and asks for a frame
  ## then. It looks on the thread that calls it -- a walk of the folder:
  ## for a folder on a network drive, or one of thousands of files, give
  ## it a longer `everyMs`, or call it from a job (`retroui/jobs`), so that
  ## the window does not wait for the disk.
  let now = int(getMonoTime().ticks div 1_000_000)
  if w.started and now - w.lookedAt < w.every:
    wakeIn(w.every - (now - w.lookedAt))
    return
  w.lookedAt = now
  wakeIn(w.every)
  let files = w.look()
  if not w.started:
    w.started = true
    w.seen = files
    return
  var i, j = 0
  while i < w.seen.len or j < files.len:
    if j >= files.len or (i < w.seen.len and w.seen[i].path < files[j].path):
      result.add FileChange(kind: fcRemoved, path: w.seen[i].path)
      inc i
    elif i >= w.seen.len or files[j].path < w.seen[i].path:
      result.add FileChange(kind: fcCreated, path: files[j].path)
      inc j
    else:
      if files[j].size != w.seen[i].size or files[j].stamp != w.seen[i].stamp:
        result.add FileChange(kind: fcChanged, path: files[j].path)
      inc i
      inc j
  w.seen = files
