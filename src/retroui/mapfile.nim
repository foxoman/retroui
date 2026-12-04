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
## `m.bytes` is the whole file as an `openArray[char]` for a parser that takes one, nothing
## copied. Where there is no mapping (a web page) the file is read into memory instead, the same
## calls working on that.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

when not defined(wasm):
  import std/[memfiles, os]

type MappedFile* = object
  ## A file mapped read-only (`mapFile`); `close` it when done.
  ok*: bool                    ## it is open (else `error` says why)
  error*: string
  data: ptr UncheckedArray[char]
  size: int
  when not defined(wasm):
    mf: MemFile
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

proc close*(m: var MappedFile) =
  ## Lets the file go (what was read from it must not be used after: copy what is kept).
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
