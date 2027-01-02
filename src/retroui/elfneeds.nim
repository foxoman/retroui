## (0.99.62) What a Linux program asks of the computer it runs on, read from the program itself: the newest glibc its symbols
## are from, and the processors it was compiled for. A compiler makes both those of its own system: one on a new
## Ubuntu can write programs that stop on a processor of 2012 ("CPU ISA level is lower than required") and on every system a
## year old ("version `GLIBC_2.43' not found") -- and none of it is seen where it was built.
##
## .. code-block:: nim
##   let n = elfNeeds(readFile("notes"))
##   echo n.arch, " ", n.glibc, " ", n.x86Level      # x86_64 2.43 3
##
## `retrokit linux` says it before it packs; `retrokit linux APP.nim` builds for the older ones.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/strutils

type ElfNeeds* = object
  ## What a program needs (`elfNeeds`).
  ok*: bool             ## it is a Linux program (ELF)
  arch*: string         ## "x86_64", "aarch64", "i686", "armhf", "riscv64" ("": another)
  glibc*: string        ## the newest glibc it asks for, "2.35" ("": none: a static program)
  x86Level*: int        ## the level of x86-64 its notes ask for: 2 (2009 on), 3 (2013 on, AVX2), 4 (AVX-512); 0: any, or not said

proc newerVersion*(a, b: string): bool =
  ## Version `a` comes after `b`: "2.43" after "2.4", "2.4.1" after "2.4".
  let x = a.split('.')
  let y = b.split('.')
  for i in 0 ..< max(x.len, y.len):
    let p = (if i < x.len: (try: parseInt(x[i]) except ValueError: 0) else: 0)
    let q = (if i < y.len: (try: parseInt(y[i]) except ValueError: 0) else: 0)
    if p != q: return p > q
  false

proc elfNeeds*(data: string): ElfNeeds =
  ## The program `data` holds, read -- its headers alone, each of its numbers checked against its end.
  if data.len < 52 or not data.startsWith("\x7FELF") or data[5] != '\1': return
  let wide = data[4] == '\2'
  proc num(at, bytes: int): int =
    # (a little-endian number; 0 past the end)
    if at < 0 or at > data.len - bytes: return 0
    var v = 0'u64
    for k in countdown(bytes - 1, 0): v = (v shl 8) or uint64(ord(data[at + k]))
    if v > uint64(high(int)): 0 else: int(v)
  result.ok = true
  result.arch = case num(18, 2)
    of 0x3E: "x86_64"
    of 0xB7: "aarch64"
    of 0x03: "i686"
    of 0x28: "armhf"
    of 0xF3: "riscv64"
    else: ""
  let word = if wide: 8 else: 4
  let table = num((if wide: 32 else: 28), word)
  let size = num((if wide: 54 else: 42), 2)
  let count = num((if wide: 56 else: 44), 2)
  if size < (if wide: 56 else: 32): return
  var loads: seq[tuple[at, place, size: int]]
  var notes: seq[tuple[at, size: int]]
  var dynamic = (at: 0, size: 0)
  for i in 0 ..< count:
    let h = table + i * size
    if h > data.len - size: break
    let at = num(h + (if wide: 8 else: 4), word)
    let inFile = num(h + (if wide: 32 else: 16), word)
    case num(h, 4)
    of 1: loads.add (at, num(h + (if wide: 16 else: 8), word), inFile)
    of 2: dynamic = (at, inFile)
    of 4: notes.add (at, inFile)
    else: discard
  # ---- the processor: the note's property "x86 ISA needed"
  for n in notes:
    var at = n.at
    let last = min(data.len, n.at + n.size)
    while at + 12 <= last:
      let name = num(at, 4)
      let desc = num(at + 4, 4)
      let text = at + 12
      if name > last - text: break
      var p = text + ((name + 3) and not 3)
      if desc > last - p: break
      if num(at + 8, 4) == 5 and name == 4 and num(text, 4) == 0x554E47:      # ("GNU", a property note)
        let ends = p + desc
        while p + 8 <= ends:
          let bytes = num(p + 4, 4)
          if bytes > ends - p - 8: break
          if num(p, 2) == 0x8002 and num(p + 2, 2) == 0xC000 and bytes == 4:    # (in halves: too much for an int of 32 bits)
            let bits = num(p + 8, 4)
            for level in 2 .. 4:
              if (bits and (1 shl (level - 1))) != 0: result.x86Level = level
          p += 8 + ((bytes + word - 1) and not (word - 1))
      let step = if wide and num(at + 8, 4) == 5: 7 else: 3
      at = text + ((name + 3) and not 3) + ((desc + step) and not step)
  # ---- glibc: the versions its symbols are asked from (the dynamic section's "version needs")
  proc inFile(place: int): int =
    for l in loads:
      if place >= l.place and place - l.place < l.size: return l.at + place - l.place
    -1
  var names, needs = -1
  var many = 0
  var d = dynamic.at
  while d + 2 * word <= min(data.len, dynamic.at + dynamic.size):
    let v = num(d + word, word)
    case num(d, word)
    of 0: break
    of 5: names = inFile(v)
    of 0x6FFFFFFE: needs = inFile(v)
    of 0x6FFFFFFF: many = v
    else: discard
    d += 2 * word
  if names < 0 or needs < 0: return
  var lib = needs
  for i in 0 ..< min(many, 1000):
    var one = lib + num(lib + 8, 4)
    for k in 0 ..< min(num(lib + 2, 2), 1000):
      let at = names + num(one + 8, 4)
      if at >= 0 and at < data.len and data.continuesWith("GLIBC_2.", at):
        var v = ""
        var c = at + 6
        while c < data.len and data[c] in {'0'..'9', '.'}:
          v.add data[c]
          inc c
        if newerVersion(v, result.glibc): result.glibc = v
      let next = num(one + 12, 4)
      if next == 0: break
      one += next
    let next = num(lib + 12, 4)
    if next == 0: break
    lib += next

const OldestGlibc* = "2.35"
  ## The glibc a program may ask for without `hardToRun` speaking: Ubuntu 22.04's, older than Debian 12's.

const glibcOf = [("Ubuntu 22.04", "2.35"), ("Debian 12", "2.36"), ("Ubuntu 24.04", "2.39"), ("Debian 13", "2.41")]

proc hardToRun*(n: ElfNeeds): seq[string] =
  ## Where a program with these needs does not start, in words, a line for each reason; empty for one that runs on most
  ## computers (no x86-64 level asked for, and a glibc no newer than `OldestGlibc`).
  if n.x86Level >= 2:
    result.add "it needs an x86-64-v" & $n.x86Level & " processor (" &
      (case n.x86Level
       of 2: "most since 2009"
       of 3: "most since 2013, with AVX2: not the small ones -- Atom, Celeron, Pentium -- of years after"
       else: "servers and a few others, with AVX-512") & "): on another it stops as it starts"
  if newerVersion(n.glibc, OldestGlibc):
    var older: seq[string]
    for (system, has) in glibcOf:
      if newerVersion(n.glibc, has): older.add system
    result.add "it needs glibc " & n.glibc & ": it does not start on " & older.join(", ") & ", or any system as old"
