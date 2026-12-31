## The resources of a Windows program or library (a PE file: .exe, .dll, a photo plug-in's
## .8bf), read on every system: what a plug-in keeps its name, its kind and its settings in.
##
## .. code-block:: nim
##   for r in peResources(readFile("Twirl.8bf")):
##     if r.kind == "PIPL": echo r.data.len
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/strutils

type
  PeResource* = object
    ## A resource of a PE file.
    kind*: string        ## its type: a name ("PIPL", "PARM") or a number ("16" a version...)
    name*: string        ## its name or number
    lang*: int           ## its language
    data*: string        ## its bytes

  PeError* = object of ValueError
    ## Not a PE file (or a damaged one).

proc bad(m: string) {.noreturn.} = raise newException(PeError, m)

proc u16(s: string; at: int): int =
  if at < 0 or at > s.len - 2: bad("the file ends early")
  ord(s[at]) or (ord(s[at + 1]) shl 8)

proc u32(s: string; at: int): int =
  ## (on 32 bits a value of 2^31 or more comes out negative: what takes it refuses that)
  if at < 0 or at > s.len - 4: bad("the file ends early")
  ord(s[at]) or (ord(s[at + 1]) shl 8) or (ord(s[at + 2]) shl 16) or (ord(s[at + 3]) shl 24)

proc isPe*(data: string): bool =
  ## Whether `data` is a PE file (a Windows program or library).
  if data.len < 0x40 or data[0 ..< 2] != "MZ": return false
  let pe = u32(data, 0x3C)
  pe > 0 and pe <= data.len - 4 and data[pe ..< pe + 4] == "PE\0\0"

proc peMachine*(data: string): int =
  ## The processor a PE file is made for: 0x14C x86, 0x8664 x64, 0xAA64 ARM64 (0: not a PE file).
  if not data.isPe: return 0
  u16(data, u32(data, 0x3C) + 4)

proc peResources*(data: string): seq[PeResource] =
  ## The resources of the PE file `data` (none when it has none). Raises `PeError` when it is not
  ## a PE file.
  # (0.99.59: a cursor -- the closures under here kept a copy of it all, made at every call)
  let data {.cursor.} = data
  if not data.isPe: bad("not a Windows program or library")
  let pe = u32(data, 0x3C)
  let nsec = u16(data, pe + 6)
  let optSize = u16(data, pe + 20)
  let opt = pe + 24
  let magic = u16(data, opt)
  let dirs = opt + (if magic == 0x20B: 112 else: 96)          # (PE32+ or PE32)
  let nDirs = u32(data, dirs - 4)
  if nDirs < 3: return
  let resRva = u32(data, dirs + 2 * 8)
  if resRva == 0: return
  # (the sections: an address in memory to where it is in the file)
  var secs: seq[(int, int, int)]
  let secAt = opt + optSize
  for i in 0 ..< nsec:
    let h = secAt + i * 40
    secs.add (u32(data, h + 12), max(u32(data, h + 8), u32(data, h + 16)), u32(data, h + 20))
  proc fileAt(rva: int): int =
    for (va, size, raw) in secs:
      # (by taking away: a damaged section's numbers never overflow, in 32 bits)
      if va >= 0 and size >= 0 and rva >= va and rva - va < size and raw >= 0 and raw <= data.len and
         rva - va <= data.len - raw: return raw + (rva - va)
    -1
  let base = fileAt(resRva)
  if base < 0: return
  proc nameAt(off: int): string =
    # (a name: its length, then UTF-16; the plug-ins' are ASCII)
    if off < 0 or off > data.len - base: return
    let at = base + off
    let n = u16(data, at)
    for i in 0 ..< n:
      let c = u16(data, at + 2 + i * 2)
      result.add(if c < 128: char(c) else: '?')
  proc entries(dirOff: int): seq[(string, int, bool)] =
    if dirOff < 0 or dirOff > data.len - base: return
    let at = base + dirOff
    let named = u16(data, at + 12)
    let ids = u16(data, at + 14)
    for i in 0 ..< min(named + ids, 4096):
      let e = at + 16 + i * 8
      let nm = u32(data, e)
      let off = u32(data, e + 4)
      let label = if (nm and 0x80000000) != 0: nameAt(nm and 0x7FFFFFFF) else: $nm
      result.add (label, off and 0x7FFFFFFF, (off and 0x80000000) != 0)
  for (kind, off1, sub1) in entries(0):
    if not sub1: continue
    for (name, off2, sub2) in entries(off1):
      if not sub2: continue
      for (lang, off3, sub3) in entries(off2):
        if sub3: continue
        if off3 < 0 or off3 > data.len - base: continue
        let e = base + off3
        let rva = u32(data, e)
        let size = u32(data, e + 4)
        let at = fileAt(rva)
        if at < 0 or size < 0 or size > data.len - at: continue
        result.add PeResource(kind: kind, name: name, lang: (try: parseInt(lang) except ValueError: 0),
                              data: data[at ..< at + size])

proc peResource*(data, kind: string): string =
  ## The first resource of type `kind` of the PE file `data` ("" when it has none).
  try:
    for r in peResources(data):
      if r.kind == kind: return r.data
  except PeError: discard
