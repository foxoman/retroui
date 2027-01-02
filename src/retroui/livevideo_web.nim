## (included by livevideo) A page: the browser's own decoder (WebCodecs, `retro.js`'s "live." calls), asked for no delay; its
## newest picture copied into the program's memory when a frame is drawn. Which codecs it has it says a moment after it is
## asked: a live video opened meanwhile begins with the answer.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

var lwAsked: array[LiveCodec, bool]

proc sysReady(codec: LiveCodec): bool =
  # ("1": it has it; "0": not; "": asked just now)
  systemCall("live.can", $ord(codec)) == "1"

proc sysOpen(v: LiveVideo) =
  let id = systemCall("live.open", $ord(v.sh.codec))
  if id.len == 0 or id == "0": put(v.sh.error, "This browser decodes no live video (WebCodecs).")
  else: v.sh.usedTurn = parseInt(id)

proc codecText(v: LiveVideo): string =
  ## (the codec as the browser wants it named, from the parameter sets: "avc1.42C01E", "hev1.1.6.L93.B0")
  let p = cast[ptr UncheckedArray[byte]](addr v.sets[0])
  for (at, n, start) in nals(p, v.setsLen):
    let k = kindOf(v.sh.codec, p[at])
    if v.sh.codec == lcH264 and k == 7 and n > 4:
      return "avc1." & toHex(p[at + 1]) & toHex(p[at + 2]) & toHex(p[at + 3])
    if v.sh.codec == lcH265 and k == 33 and n > 16:
      # (profile_tier_level: after the two bytes of the head and one of the layers; its emulation bytes taken out)
      var b = Bits(p: cast[ptr UncheckedArray[byte]](addr p[at]), n: n, at: 3)
      let space = b.bits(2)
      let tier = b.bit()
      let profile = b.bits(5)
      var flags = 0'u32
      for i in 0 .. 31: flags = flags or uint32(b.bit()) shl i
      var more: array[6, int]
      for x in more.mitems: x = b.bits(8)
      let level = b.bits(8)
      result = "hev1." & (if space > 0: $chr(ord('A') + space - 1) else: "") & $profile & "." &
               toHex(flags).strip(trailing = false, chars = {'0'}) & (if tier == 1: ".H" else: ".L") & $level
      var last = 5
      while last >= 0 and more[last] == 0: dec last
      for i in 0 .. last: result.add "." & toHex(more[i], 2).strip(trailing = false, chars = {'0'})

proc sysPush(v: LiveVideo; head: int; p: ptr UncheckedArray[byte]; len: int; key: bool; n: int64): bool =
  let words = $v.sh.usedTurn & " " & $cast[uint](addr v.sets[0]) & " " & $head & " " & $cast[uint](p) & " " & $len & " " &
              (if key: "1 " else: "0 ") & $n & " " & (if key: codecText(v) else: "-")
  systemCall("live.feed", words) == "1"

proc sysLevel(v: LiveVideo): int =
  try: parseInt(systemCall("live.waiting", $v.sh.usedTurn)) except ValueError: 0

proc sysShut(v: LiveVideo) =
  if v.sh.usedTurn > 0: discard systemCall("live.close", $v.sh.usedTurn)

proc sysTend(v: LiveVideo) =
  ## (what the page has: "how many pictures, the newest's number, its width, its height, 1 when it is new, milliseconds a
  ## picture, what decodes it, an error"; then its pixels taken)
  let f = systemCall("live.state", $v.sh.usedTurn).split('\t')
  if f.len < 8: return
  let sh = v.sh
  try:
    sh.pictures = parseInt(f[0])
    sh.delay = parseFloat(f[5])
    put(sh.name, f[6].cstring)
    if f[7].len > 0:
      if f[7][0] == '!':
        sh.failed = true
        put(sh.error, f[7][1 .. ^1].cstring)
      else: sh.wantKey = true
    if f[4] == "1":
      let w = parseInt(f[2])
      let h = parseInt(f[3])
      let d = backFor(sh, w, h)
      if systemCall("live.take", $sh.usedTurn & " " & $cast[uint](d)) == "1":
        swap(sh.back, sh.ready)
        sh.fresh = true
        sh.outW = w
        sh.outH = h
        sh.got = parseInt(f[1])
  except ValueError: discard
