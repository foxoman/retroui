## A file read where it lies (0.99): mapped into the app's memory read-only, its bytes read as
## they are wanted, by the system's pages -- a playlist of 200 MB, a guide's XML, a dictionary
## -- never copied whole into the app's own memory, and let go as a whole when it is closed.
##
## .. code-block:: nim
##   import retroui/mapfile
##
##   var m = mapFile(path)
##   if m.ok:
##     for line in m.lineSpans:              # (no copy: where each line is)
##       if m.startsWith(line.a, "#EXTINF"): channels.add m.text(line)
##     m.close()
##
## A file the app brings with it -- a dictionary, a pack of pictures -- is `mapAsset("words.db")` (0.99.59): on Android
## read in the package itself, elsewhere from the `assets` folder beside the program.
##
## `m.bytes` is the whole file as an `openArray[char]` for a parser that takes one, nothing
## copied. Where there is no mapping (a web page) the file is read into memory instead, the same
## calls working on that.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

from uirelays/target import androidApp

const inPackage = androidApp or defined(retroAndroidMock)    # (assets are no files: the glue reads them)

when not defined(wasm):
  import std/[memfiles, os]
else:
  from std/os import fileExists, `/`

when inPackage:
  proc assetMap(name: cstring; base: ptr pointer; mapped, size: ptr int64; why: ptr cint): pointer
    {.importc: "uirelays_asset_map", cdecl.}
  proc munmap(p: pointer; n: csize_t): cint {.importc, header: "<sys/mman.h>".}

type MappedFile* = object
  ## A file mapped read-only (`mapFile`); `close` it when done.
  ok*: bool                    ## it is open (else `error` says why)
  error*: string
  data: ptr UncheckedArray[char]
  size: int
  when not defined(wasm):
    mf: MemFile
  when inPackage:
    base: pointer              # (an asset's own mapping: `mapAsset`)
    mapped: int
  copy: string                 # (where it cannot be mapped: the file read)

proc mapFile*(path: string): MappedFile =
  ## `path` mapped read-only. `ok` false (and `error`) when it cannot be opened; an empty file is
  ## `ok` with nothing in it.
  when defined(wasm):
    try:
      result.copy = readFile(path)
      result.size = result.copy.len
      if result.size > 0: result.data = cast[ptr UncheckedArray[char]](addr result.copy[0])
      result.ok = true
    except IOError as e: result.error = e.msg
  else:
    try:
      let sz = getFileSize(path)
      if sz == 0:
        result.ok = true
        return
      result.mf = memfiles.open(path, mode = fmRead)
      result.size = result.mf.size
      result.data = cast[ptr UncheckedArray[char]](result.mf.mem)
      result.ok = true
    except OSError, IOError:
      result.error = getCurrentExceptionMsg()

proc assetFile*(name: string): string =
  ## (0.99.59) Where a file the app brings with it is, once packaged with `--files:DIR` (`retrokit linux`, `mac`,
  ## `msix`, `web`, `retroios`): beside the program, in a Mac app's Resources, a web app's /app, share/PROGRAM/files
  ## on Linux; and in `assets/` beside the program or in the current folder, while the app is being written. "" when
  ## it is in none. Android: "" -- its assets are no files, `mapAsset` reads them.
  when inPackage: return ""
  else:
    when defined(wasm): (let places = ["/app", "/app/assets", "assets"])
    else:
      let own = getAppDir()
      let places = [own / "assets", own, own / ".." / "Resources",
                    own / ".." / "share" / getAppFilename().extractFilename / "files", "assets"]
    for p in places:
      if fileExists(p / name): return p / name

proc mapAsset*(name: string): MappedFile =
  ## (0.99.59, Daftar's) A file the app brings with it (`--files:DIR` of the kit's packagers), mapped read-only: `name`
  ## in the package's `assets/` on Android, else where `assetFile` finds it. Android reads it in the package, nothing copied, where it
  ## is stored as it is -- `retroapk --store:"*.pack"` --; one the package (or a store that packs it again) deflated is
  ## copied out into the app's cache, once for each version installed. `ok` false, `error` why: it is not there.
  when inPackage:
    var mapped, size: int64
    var why: cint
    let p = assetMap(cstring(name), addr result.base, addr mapped, addr size, addr why)
    result.data = cast[ptr UncheckedArray[char]](p)
    (result.mapped, result.size) = (int(mapped), int(size))
    result.ok = why == 0
    if why != 0:
      result.error = name & (if why == 1: ": no such asset" elif why == 2: ": no room to unpack it"
                             else: ": it cannot be mapped")
  else:
    let path = assetFile(name)
    if path.len > 0: result = mapFile(path)
    else: result.error = name & ": no such asset"

proc close*(m: var MappedFile) =
  ## Lets the file go (what was read from it must not be used after: copy what is kept).
  when inPackage:
    if m.base != nil:
      discard munmap(m.base, csize_t(m.mapped))
      m = MappedFile()
      return
  when not defined(wasm):
    if m.ok and m.size > 0:
      try: m.mf.close() except OSError: discard
  m.copy = ""
  m.data = nil
  m.size = 0
  m.ok = false

proc len*(m: MappedFile): int {.inline.} = m.size
  ## How many bytes the file has.

proc `[]`*(m: MappedFile; i: int): char {.inline.} =
  ## The byte at `i`.
  if i < 0 or i >= m.size: raise newException(IndexDefect, "index " & $i & " not in 0 .. " & $(m.size - 1))
  m.data[i]

proc dataPtr*(m: MappedFile): ptr UncheckedArray[char] {.inline.} =
  ## (where its bytes are: `bytes`)
  m.data

template bytes*(m: MappedFile): openArray[char] =
  ## The whole file as an `openArray[char]` -- nothing copied -- for a parser that takes one.
  toOpenArray(m.dataPtr, 0, m.len - 1)

template bytes*(m: MappedFile; s: Slice[int]): openArray[char] =
  ## The bytes of `s` as an `openArray[char]`, nothing copied.
  toOpenArray(m.dataPtr, max(0, s.a), min(m.len - 1, s.b))

proc text*(m: MappedFile; s: Slice[int]): string =
  ## The bytes of `s` as a string (a copy: kept after `close`).
  let a = max(0, s.a)
  let b = min(m.size - 1, s.b)
  if b < a: return ""
  result = newString(b - a + 1)
  copyMem(addr result[0], addr m.data[a], b - a + 1)

proc startsWith*(m: MappedFile; at: int; s: string): bool =
  ## The bytes from `at` are `s`.
  if at < 0 or at + s.len > m.size: return false
  for i in 0 ..< s.len:
    if m.data[at + i] != s[i]: return false
  true

proc find*(m: MappedFile; c: char; start = 0): int =
  ## Where `c` is first, from `start`; -1 when it isn't.
  for i in max(0, start) ..< m.size:
    if m.data[i] == c: return i
  -1

proc find*(m: MappedFile; s: string; start = 0): int =
  ## Where `s` is first, from `start`; -1 when it isn't.
  if s.len == 0: return max(0, start)
  var i = max(0, start)
  while i + s.len <= m.size:
    if m.data[i] == s[0] and m.startsWith(i, s): return i
    inc i
  -1

iterator lineSpans*(m: MappedFile): Slice[int] =
  ## Where each line is (without its "\n" or "\r\n"), the first to the last -- nothing copied
  ## (`text`, `bytes`, `startsWith` read them).
  var a = 0
  while a < m.size:
    var e = a
    while e < m.size and m.data[e] != '\n': inc e
    var b = e - 1
    if b >= a and m.data[b] == '\r': dec b
    yield a .. b
    a = e + 1
