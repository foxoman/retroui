## Fax pictures unpacked (0.99.62): CCITT's Group 3 (T.4, one line by itself or by the line over it) and Group 4 (T.6) --
## what scanners put in TIFF files and PDFs. One bit a pixel, black as 1, each row from a byte's start.
##
## .. code-block:: nim
##   let rows = faxDecode(bytes, width, height, fkGroup4)     # (width + 7) div 8 bytes a row
##
## A damaged picture is given as far as it can be read: the line that is broken is the one over it again (Group 3, which goes
## on at its next line's mark), or the rest is white (Group 4).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

type FaxKind* = enum
  ## How the lines are packed.
  fkRuns       ## each line by itself, from a byte's start, no marks between them (TIFF's compression 2)
  fkGroup3     ## each by itself, a mark before it (T.4, one-dimensional; PDF's K = 0)
  fkGroup3Two  ## some by the line over them (T.4, two-dimensional; PDF's K > 0)
  fkGroup4     ## all by the line over them, no marks (T.6; PDF's K < 0)

const
  whiteEnds = ["00110101", "000111", "0111", "1000", "1011", "1100", "1110", "1111", "10011", "10100", "00111", "01000",
    "001000", "000011", "110100", "110101", "101010", "101011", "0100111", "0001100", "0001000", "0010111", "0000011",
    "0000100", "0101000", "0101011", "0010011", "0100100", "0011000", "00000010", "00000011", "00011010", "00011011",
    "00010010", "00010011", "00010100", "00010101", "00010110", "00010111", "00101000", "00101001", "00101010", "00101011",
    "00101100", "00101101", "00000100", "00000101", "00001010", "00001011", "01010010", "01010011", "01010100", "01010101",
    "00100100", "00100101", "01011000", "01011001", "01011010", "01011011", "01001010", "01001011", "00110010", "00110011",
    "00110100"]
  whiteMakes = ["11011", "10010", "010111", "0110111", "00110110", "00110111", "01100100", "01100101", "01101000", "01100111",
    "011001100", "011001101", "011010010", "011010011", "011010100", "011010101", "011010110", "011010111", "011011000",
    "011011001", "011011010", "011011011", "010011000", "010011001", "010011010", "011000", "010011011"]
  blackEnds = ["0000110111", "010", "11", "10", "011", "0011", "0010", "00011", "000101", "000100", "0000100", "0000101",
    "0000111", "00000100", "00000111", "000011000", "0000010111", "0000011000", "0000001000", "00001100111", "00001101000",
    "00001101100", "00000110111", "00000101000", "00000010111", "00000011000", "000011001010", "000011001011",
    "000011001100", "000011001101", "000001101000", "000001101001", "000001101010", "000001101011", "000011010010",
    "000011010011", "000011010100", "000011010101", "000011010110", "000011010111", "000001101100", "000001101101",
    "000011011010", "000011011011", "000001010100", "000001010101", "000001010110", "000001010111", "000001100100",
    "000001100101", "000001010010", "000001010011", "000000100100", "000000110111", "000000111000", "000000100111",
    "000000101000", "000001011000", "000001011001", "000000101011", "000000101100", "000001011010", "000001100110",
    "000001100111"]
  blackMakes = ["0000001111", "000011001000", "000011001001", "000001011011", "000000110011", "000000110100", "000000110101",
    "0000001101100", "0000001101101", "0000001001010", "0000001001011", "0000001001100", "0000001001101", "0000001110010",
    "0000001110011", "0000001110100", "0000001110101", "0000001110110", "0000001110111", "0000001010010", "0000001010011",
    "0000001010100", "0000001010101", "0000001011010", "0000001011011", "0000001100100", "0000001100101"]
  bothMakes = ["00000001000", "00000001100", "00000001101", "000000010010", "000000010011", "000000010100", "000000010101",
    "000000010110", "000000010111", "000000011100", "000000011101", "000000011110", "000000011111"]

type
  Code = object
    bits: int8                  ## how long it is (0: no such code)
    run: int16                  ## the pixels it says
  Table = array[8192, Code]     ## (by the next 13 bits)

proc fill(t: var Table; code: string; run: int) =
  var v = 0
  for c in code: v = v * 2 + ord(c == '1')
  let free = 13 - code.len
  for k in 0 ..< (1 shl free): t[(v shl free) or k] = Code(bits: int8(code.len), run: int16(run))

proc table(ends, makes: openArray[string]): Table =
  for i, c in ends: result.fill(c, i)
  for i, c in makes: result.fill(c, 64 * (i + 1))
  for i, c in bothMakes: result.fill(c, 1792 + 64 * i)

var
  white, black: Table
  made = false

proc ready() =
  ## (the tables made as the first fax is read: 64 KB a program without one never touches)
  if not made:
    white = table(whiteEnds, whiteMakes)
    black = table(blackEnds, blackMakes)
    made = true

{.push boundChecks: off, overflowChecks: off.}

type Bits = object
  p: ptr UncheckedArray[byte]
  n, at: int                    ## (its bits, and the one that is next)
  mirrored: bool                ## the lowest bit of a byte first

proc peek(b: Bits; k: int): int {.inline.} =
  ## The next `k` bits (16 at most), zeros past the end.
  var v = 0
  let byt = b.at shr 3
  for i in 0 .. 2:
    var x = if byt + i < (b.n shr 3): int(b.p[byt + i]) else: 0
    if b.mirrored:
      x = ((x and 0x0F) shl 4) or (x shr 4)
      x = ((x and 0x33) shl 2) or ((x shr 2) and 0x33)
      x = ((x and 0x55) shl 1) or ((x shr 1) and 0x55)
    v = (v shl 8) or x
  (v shr (24 - (b.at and 7) - k)) and ((1 shl k) - 1)

proc run(b: var Bits; color: int): int {.inline.} =
  ## The length of the next run; -1: no code is there.
  while true:
    let i = b.peek(13)
    let c = if color == 0: white[i] else: black[i]
    if c.bits == 0 or b.at + int(c.bits) > b.n: return -1
    b.at += int(c.bits)
    result += int(c.run)
    if c.run < 64: return
    if result > 100_000: return -1

proc pastMark(b: var Bits): bool =
  ## Past a line's mark (eleven zeros or more, a one) when one is next.
  var at = b.at
  var zeros = 0
  while at < b.n:
    var x = int(b.p[at shr 3])
    let k = at and 7
    let bit = if b.mirrored: (x shr k) and 1 else: (x shr (7 - k)) and 1
    inc at
    if bit == 0: inc zeros
    else:
      if zeros < 11: return false
      b.at = at
      return true
  false

proc toMark(b: var Bits): bool =
  ## Past the next mark, wherever it is; false, and at the end, when there is none. (0.99.63: in one go. Looked for from each
  ## bit anew, a page that ends in zeros was read to its end as often as it has bits: six kilobytes took 24 seconds.)
  var zeros = 0
  while b.at < b.n:
    let x = int(b.p[b.at shr 3])
    let k = b.at and 7
    inc b.at
    if (if b.mirrored: (x shr k) and 1 else: (x shr (7 - k)) and 1) == 0: inc zeros
    elif zeros >= 11: return true
    else: zeros = 0
  false

proc blacken(row: ptr UncheckedArray[byte]; a, b: int) {.inline.} =
  ## Pixels `a ..< b` of a row made black.
  var x = a
  while x < b and (x and 7) != 0:
    row[x shr 3] = row[x shr 3] or byte(0x80 shr (x and 7))
    inc x
  while x + 8 <= b:
    row[x shr 3] = 0xFF
    x += 8
  while x < b:
    row[x shr 3] = row[x shr 3] or byte(0x80 shr (x and 7))
    inc x

proc faxDecode*(data: openArray[byte]; w, h: int; kind: FaxKind; mirrored = false; byteRows = false): seq[byte] =
  ## The rows of a picture `w` x `h`, black as 1, `(w + 7) div 8` bytes each; those the data lacks are white. `mirrored`: the
  ## lowest bit of each byte comes first (TIFF's FillOrder 2). `byteRows`: each line begins at a byte's start (PDF's
  ## EncodedByteAlign; `fkRuns` always does).
  if w <= 0 or h <= 0 or w > 1_000_000 or h > high(int) div w: return
  ready()
  let stride = (w + 7) div 8
  result = newSeq[byte](stride * h)
  if data.len == 0: return
  var b = Bits(p: cast[ptr UncheckedArray[byte]](unsafeAddr data[0]), n: data.len * 8, mirrored: mirrored)
  # (where each line changes its color: the places of the line over this one, and this one's; two past the end at its end)
  var over = newSeq[int32](w + 4)
  var here = newSeq[int32](w + 4)
  var overN = 0
  for k in 0 .. 3: over[k] = int32(w)
  for y in 0 ..< h:
    if (byteRows or kind == fkRuns) and (b.at and 7) != 0: b.at += 8 - (b.at and 7)
    if b.at >= b.n: break
    var alone = kind in {fkRuns, fkGroup3}
    if kind in {fkGroup3, fkGroup3Two}:
      var marks = 0
      while b.pastMark():
        inc marks
        if kind == fkGroup3Two:
          alone = b.peek(1) == 1
          b.at += 1
        if marks >= 2: break
      if marks >= 2: break                       # (the picture's end: marks one after the other)
      if marks == 0 and kind == fkGroup3Two and y == 0: alone = true
    var n = 0
    var a0 = 0
    var color = 0
    var broken = false
    template change(x: int) =
      # (a place where the color changes: within the line, never back)
      here[n] = int32(x)
      inc n
      color = color xor 1
    if alone:
      while a0 < w:
        let r = b.run(color)
        if r < 0:
          broken = true
          break
        a0 = min(w, a0 + r)
        if n > w: break
        change(a0)
    else:
      var at = 0                                 # (the first change of the line over this one that may count)
      var start = true
      while a0 < w:
        # b1: the first change right of a0 on the line over this one, to the color that is not ours now
        if start: at = 0                         # (from before the first pixel: a change at 0 counts)
        else:
          at = max(0, at - 2)
          while at < overN and (int(over[at]) <= a0 or (at and 1) != color): inc at
        let b1 = if at < overN: int(over[at]) else: w
        let b2 = if at + 1 < overN: int(over[at + 1]) else: w
        let v = b.peek(7)
        if (v and 0x40) != 0:                    # V0
          b.at += 1
          a0 = b1
          change(a0)
        elif (v shr 4) in [2, 3]:                # VL1, VR1
          b.at += 3
          a0 = clamp(if (v shr 4) == 3: b1 + 1 else: b1 - 1, a0, w)
          change(a0)
        elif (v shr 4) == 1:                     # a run of each color
          b.at += 3
          let r1 = b.run(color)
          let r2 = if r1 < 0: -1 else: b.run(color xor 1)
          if r2 < 0:
            broken = true
            break
          a0 = min(w, a0 + r1)
          change(a0)
          a0 = min(w, a0 + r2)
          change(a0)
        elif (v shr 3) == 1:                     # past both
          b.at += 4
          a0 = b2
        elif (v shr 1) in [2, 3]:                # VL2, VR2
          b.at += 6
          a0 = clamp(if (v shr 1) == 3: b1 + 2 else: b1 - 2, a0, w)
          change(a0)
        elif v in [2, 3]:                        # VL3, VR3
          b.at += 7
          a0 = clamp(if v == 3: b1 + 3 else: b1 - 3, a0, w)
          change(a0)
        else:
          broken = true                          # (its end, or nothing known)
          break
        start = false
        if n > w or b.at > b.n: break
    if broken:
      if kind == fkGroup4 or kind == fkRuns and b.at >= b.n: break
      # (on from the next mark; this line as the one over it)
      if not b.toMark() or b.at >= b.n: break
      b.at -= 12                                 # (the mark is the next line's: eleven zeros and the one)
      if y > 0: copyMem(addr result[y * stride], addr result[(y - 1) * stride], stride)
      continue
    # the black runs: from each odd change to the next
    let row = cast[ptr UncheckedArray[byte]](addr result[y * stride])
    var k = 0
    while k < n:
      let x0 = int(here[k])
      let x1 = if k + 1 < n: int(here[k + 1]) else: w
      if x1 > x0: blacken(row, x0, x1)
      k += 2
    here[n] = int32(w)
    here[n + 1] = int32(w)
    swap(here, over)
    overN = n

{.pop.}
