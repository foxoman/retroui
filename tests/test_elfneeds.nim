## What a Linux program asks of the computer it runs on (0.99.62, `retroui/elfneeds`): programs of a few hundred bytes
## written here -- their processor's level, their glibc --, cut and spoiled ones, and this test itself on Linux.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, osproc, strutils]
import retroui/[elfneeds, linuxpkg]

proc le(v: int64; n: int): string =                     # (0.99.63: `v` of 64 bits: 0xC0000002 is no int where one has 32)
  for k in 0 ..< n: result.add char(int((v shr (8 * k)) and 255))

proc program(machine, isa: int; glibc: openArray[string]; wide = true): string =
  ## An ELF of headers alone: a load, a dynamic section with what it asks libc for, the property note.
  let w = if wide: 8 else: 4
  let base = 0x10000
  let heads = if wide: 64 + 3 * 56 else: 52 + 3 * 32
  var names = "\0libc.so.6\0"
  var at: seq[int]
  for g in glibc:
    at.add names.len
    names.add g & "\0"
  while names.len mod 8 != 0: names.add '\0'
  var needs = le(1, 2) & le(glibc.len, 2) & le(1, 4) & le(16, 4) & le(0, 4)
  for i, a in at: needs.add le(0, 4) & le(0, 2) & le(2 + i, 2) & le(a, 4) & le((if i < at.high: 16 else: 0), 4)
  let namesAt = heads
  let needsAt = namesAt + names.len
  let dynAt = needsAt + needs.len
  let dyn = le(5, w) & le(base + namesAt, w) & le(0x6FFFFFFE, w) & le(base + needsAt, w) &
            le(0x6FFFFFFF, w) & le(1, w) & le(0, 2 * w)
  let noteAt = dynAt + dyn.len
  let pad = if wide: 4 else: 0
  let props = le(0xC0000002, 4) & le(4, 4) & le(3, 4) & le(0, pad) & le(0xC0008002, 4) & le(4, 4) & le(isa, 4) & le(0, pad)
  let note = le(4, 4) & le(props.len, 4) & le(5, 4) & "GNU\0" & props
  let size = noteAt + note.len
  result = "\x7FELF" & char(if wide: 2 else: 1) & "\x01\x01" & repeat('\0', 9) & le(3, 2) & le(machine, 2) & le(1, 4) &
           le(0, w) & le((if wide: 64 else: 52), w) & le(0, w) & le(0, 4) &
           le((if wide: 64 else: 52), 2) & le((if wide: 56 else: 32), 2) & le(3, 2) & le(0, 6)
  for (kind, a, n) in [(1, 0, size), (2, dynAt, dyn.len), (4, noteAt, note.len)]:
    if wide: result.add le(kind, 4) & le(4, 4) & le(a, 8) & le(base + a, 8) & le(base + a, 8) & le(n, 8) & le(n, 8) & le(8, 8)
    else: result.add le(kind, 4) & le(a, 4) & le(base + a, 4) & le(base + a, 4) & le(n, 4) & le(n, 4) & le(4, 4) & le(4, 4)
  doAssert result.len == heads
  result.add names & needs & dyn & note

block read:
  var n = elfNeeds(program(0x3E, 0b0111, ["GLIBC_2.4", "GLIBC_2.43", "GLIBC_2.2.5", "GLIBC_ABI_DT_RELR"]))
  doAssert n.ok and n.arch == "x86_64" and n.glibc == "2.43" and n.x86Level == 3, $n
  n = elfNeeds(program(0x3E, 1, ["GLIBC_2.31"]))
  doAssert n.glibc == "2.31" and n.x86Level == 0, $n
  n = elfNeeds(program(0x03, 0b0010, ["GLIBC_2.1", "GLIBC_2.0"], wide = false))
  doAssert n.arch == "i686" and n.glibc == "2.1" and n.x86Level == 2, $n
  n = elfNeeds(program(0xB7, 0, ["GLIBC_2.17"]))
  doAssert n.arch == "aarch64" and n.glibc == "2.17", $n
  for other in ["", "MZ", "#!/bin/sh\necho hello, a script of more than fifty bytes in its two lines\n"]: doAssert not elfNeeds(other).ok

block told:
  doAssert hardToRun(elfNeeds(program(0x3E, 1, ["GLIBC_2.35"]))).len == 0
  let said = hardToRun(elfNeeds(program(0x3E, 0b0111, ["GLIBC_2.38"])))
  doAssert said.len == 2 and "x86-64-v3" in said[0] and "Debian 12" in said[1] and "24.04" notin said[1], $said

block spoiled:
  # cut anywhere, a byte of it anything: never a fault, never for long
  let whole = program(0x3E, 0b0111, ["GLIBC_2.38", "GLIBC_2.4"])
  for k in 0 .. whole.len: discard elfNeeds(whole[0 ..< k])
  var s = whole
  for k in 0 ..< whole.len:
    for v in ['\0', '\x01', '\x7F', '\xFF']:
      s[k] = v
      discard elfNeeds(s)
    s[k] = whole[k]

block packed:
  # the .deb says what the program needs, and is for the program's machine, not this one's
  let dir = getTempDir() / "retro-elfneeds"
  createDir(dir)
  let arm = dir / "notes"
  writeFile(arm, program(0xB7, 0, ["GLIBC_2.38"]))
  let made = makeLinuxPackages(LinuxApp(id: "notes", name: "Notes", version: "1.0", program: arm, depends: @["libx"]), dir / "out")
  doAssert made[0].endsWith("notes_1.0_arm64.deb") and made[1].endsWith("aarch64.rpm"), $made
  when defined(linux):
    if findExe("dpkg-deb").len > 0:
      let said = execCmdEx("dpkg-deb -I " & quoteShell(made[0])).output
      doAssert "Depends: libx, libc6 (>= 2.38)" in said and "Architecture: arm64" in said, said
    let me = elfNeeds(readFile(getAppFilename()))
    doAssert me.ok and me.arch.len > 0, $me
  removeDir(dir)

echo "elfneeds tests passed"
