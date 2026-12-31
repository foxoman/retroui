## A file's checksums, as a file manager's Properties shows them: CRC-32, MD5, SHA-1, SHA-256 and
## SHA-512, several at once in one reading of the file, worked out on a thread of their own (a
## piece a frame where there are no threads, as on the web) while the window goes on. Paste the
## one a download page gives and `sameHash` says whether it is that file.
##
## ```nim
## import retroui/digest
## echo hashHex(hkSha256, "abc")                 # ba7816bf...
## var j = newFileHashJob(path, {hkMd5, hkSha256})
## # every frame:
## j.update()
## if j.finished: echo j.results[hkSha256]
## ```
##
## Plain Nim, safe on any thread (`Hasher`). SHA-256 is `retroui/sha2`'s.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, monotimes, times]
import threadstart
import sha2

when compileOption("threads") and not defined(wasm):
  import std/typedthreads

type
  HashKind* = enum
    ## A checksum.
    hkCrc32 = "CRC-32", hkMd5 = "MD5", hkSha1 = "SHA-1", hkSha256 = "SHA-256", hkSha512 = "SHA-512"

  Md5 = object
    s: array[4, uint32]
    buf: array[64, byte]
    used: int
    total: uint64

  Sha1 = object
    h: array[5, uint32]
    buf: array[64, byte]
    used: int
    total: uint64

  Sha512 = object
    h: array[8, uint64]
    buf: array[128, byte]
    used: int
    total: uint64

  Hasher* = object
    ## The checksums `kinds` of bytes given a piece at a time (`update`, then `finish`).
    kinds*: set[HashKind]
    crc: uint32
    md5: Md5
    sha1: Sha1
    sha256: Sha256
    sha512: Sha512

# ---- CRC-32 (IEEE 802.3, as zip and PNG have it) ----------------------------------------------------

proc makeCrcTable(): array[256, uint32] =
  for n in 0 ..< 256:
    var c = uint32(n)
    for _ in 0 ..< 8:
      c = if (c and 1) != 0: 0xEDB88320'u32 xor (c shr 1) else: c shr 1
    result[n] = c

const crcTable = makeCrcTable()

proc crcUpdate(crc: uint32; p: ptr UncheckedArray[byte]; n: int): uint32 =
  result = crc
  for i in 0 ..< n:
    result = crcTable[int((result xor uint32(p[i])) and 0xFF)] xor (result shr 8)

# ---- the block buffer the others share ----------------------------------------------------------------

template feed(s: typed; data: ptr UncheckedArray[byte]; n: int; blockLen: static int;
              compressIt: untyped) =
  var i = 0
  s.total += uint64(n)
  if s.used > 0:
    while i < n and s.used < blockLen:
      s.buf[s.used] = data[i]
      inc s.used
      inc i
    if s.used == blockLen:
      compressIt(s, cast[ptr UncheckedArray[byte]](addr s.buf[0]))
      s.used = 0
  while n - i >= blockLen:
    compressIt(s, cast[ptr UncheckedArray[byte]](addr data[i]))
    i += blockLen
  while i < n:
    s.buf[s.used] = data[i]
    inc s.used
    inc i

proc rotl(x: uint32; n: int): uint32 {.inline.} = (x shl n) or (x shr (32 - n))
proc rotr64(x: uint64; n: int): uint64 {.inline.} = (x shr n) or (x shl (64 - n))

# ---- MD5 (RFC 1321) -------------------------------------------------------------------------------------

const
  md5K = block:
    var k: array[64, uint32]
    const t = [0xd76aa478'u32, 0xe8c7b756'u32, 0x242070db'u32, 0xc1bdceee'u32, 0xf57c0faf'u32,
               0x4787c62a'u32, 0xa8304613'u32, 0xfd469501'u32, 0x698098d8'u32, 0x8b44f7af'u32,
               0xffff5bb1'u32, 0x895cd7be'u32, 0x6b901122'u32, 0xfd987193'u32, 0xa679438e'u32,
               0x49b40821'u32, 0xf61e2562'u32, 0xc040b340'u32, 0x265e5a51'u32, 0xe9b6c7aa'u32,
               0xd62f105d'u32, 0x02441453'u32, 0xd8a1e681'u32, 0xe7d3fbc8'u32, 0x21e1cde6'u32,
               0xc33707d6'u32, 0xf4d50d87'u32, 0x455a14ed'u32, 0xa9e3e905'u32, 0xfcefa3f8'u32,
               0x676f02d9'u32, 0x8d2a4c8a'u32, 0xfffa3942'u32, 0x8771f681'u32, 0x6d9d6122'u32,
               0xfde5380c'u32, 0xa4beea44'u32, 0x4bdecfa9'u32, 0xf6bb4b60'u32, 0xbebfbc70'u32,
               0x289b7ec6'u32, 0xeaa127fa'u32, 0xd4ef3085'u32, 0x04881d05'u32, 0xd9d4d039'u32,
               0xe6db99e5'u32, 0x1fa27cf8'u32, 0xc4ac5665'u32, 0xf4292244'u32, 0x432aff97'u32,
               0xab9423a7'u32, 0xfc93a039'u32, 0x655b59c3'u32, 0x8f0ccc92'u32, 0xffeff47d'u32,
               0x85845dd1'u32, 0x6fa87e4f'u32, 0xfe2ce6e0'u32, 0xa3014314'u32, 0x4e0811a1'u32,
               0xf7537e82'u32, 0xbd3af235'u32, 0x2ad7d2bb'u32, 0xeb86d391'u32]
    for i in 0 ..< 64: k[i] = t[i]
    k
  md5R = [7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
          5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
          4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
          6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21]

proc md5Block(s: var Md5; p: ptr UncheckedArray[byte]) =
  var m: array[16, uint32]
  for i in 0 ..< 16:
    m[i] = uint32(p[4*i]) or (uint32(p[4*i+1]) shl 8) or (uint32(p[4*i+2]) shl 16) or
           (uint32(p[4*i+3]) shl 24)
  var a = s.s[0]
  var b = s.s[1]
  var c = s.s[2]
  var d = s.s[3]
  for i in 0 ..< 64:
    var f: uint32
    var g: int
    case i div 16
    of 0:
      f = (b and c) or ((not b) and d)
      g = i
    of 1:
      f = (d and b) or ((not d) and c)
      g = (5 * i + 1) mod 16
    of 2:
      f = b xor c xor d
      g = (3 * i + 5) mod 16
    else:
      f = c xor (b or (not d))
      g = (7 * i) mod 16
    let t = d
    d = c
    c = b
    b = b + rotl(a + f + md5K[i] + m[g], md5R[i])
    a = t
  s.s[0] += a
  s.s[1] += b
  s.s[2] += c
  s.s[3] += d

proc initMd5(): Md5 =
  Md5(s: [0x67452301'u32, 0xefcdab89'u32, 0x98badcfe'u32, 0x10325476'u32])

proc finishMd5(s: var Md5): string =
  let bits = s.total * 8
  var pad: array[72, byte]
  pad[0] = 0x80
  let padLen = (if s.used < 56: 56 - s.used else: 120 - s.used)
  for i in 0 ..< 8: pad[padLen + i] = byte((bits shr (8 * i)) and 0xFF)
  feed(s, cast[ptr UncheckedArray[byte]](addr pad[0]), padLen + 8, 64, md5Block)
  for w in s.s:
    for i in 0 ..< 4: result.add toHex(int((w shr (8 * i)) and 0xFF), 2)

# ---- SHA-1 (FIPS 180-4) ------------------------------------------------------------------------------

proc sha1Block(s: var Sha1; p: ptr UncheckedArray[byte]) =
  var w: array[80, uint32]
  for i in 0 ..< 16:
    w[i] = (uint32(p[4*i]) shl 24) or (uint32(p[4*i+1]) shl 16) or (uint32(p[4*i+2]) shl 8) or
           uint32(p[4*i+3])
  for i in 16 ..< 80: w[i] = rotl(w[i-3] xor w[i-8] xor w[i-14] xor w[i-16], 1)
  var a = s.h[0]
  var b = s.h[1]
  var c = s.h[2]
  var d = s.h[3]
  var e = s.h[4]
  for i in 0 ..< 80:
    var f, k: uint32
    if i < 20:
      f = (b and c) or ((not b) and d)
      k = 0x5A827999'u32
    elif i < 40:
      f = b xor c xor d
      k = 0x6ED9EBA1'u32
    elif i < 60:
      f = (b and c) or (b and d) or (c and d)
      k = 0x8F1BBCDC'u32
    else:
      f = b xor c xor d
      k = 0xCA62C1D6'u32
    let t = rotl(a, 5) + f + e + k + w[i]
    e = d
    d = c
    c = rotl(b, 30)
    b = a
    a = t
  s.h[0] += a
  s.h[1] += b
  s.h[2] += c
  s.h[3] += d
  s.h[4] += e

proc initSha1(): Sha1 =
  Sha1(h: [0x67452301'u32, 0xEFCDAB89'u32, 0x98BADCFE'u32, 0x10325476'u32, 0xC3D2E1F0'u32])

proc finishSha1(s: var Sha1): string =
  let bits = s.total * 8
  var pad: array[72, byte]
  pad[0] = 0x80
  let padLen = (if s.used < 56: 56 - s.used else: 120 - s.used)
  for i in 0 ..< 8: pad[padLen + i] = byte((bits shr (56 - 8 * i)) and 0xFF)
  feed(s, cast[ptr UncheckedArray[byte]](addr pad[0]), padLen + 8, 64, sha1Block)
  for w in s.h: result.add toHex(int64(w), 8)

# ---- SHA-512 (FIPS 180-4) ----------------------------------------------------------------------------

const sha512K = [
  0x428a2f98d728ae22'u64, 0x7137449123ef65cd'u64, 0xb5c0fbcfec4d3b2f'u64, 0xe9b5dba58189dbbc'u64,
  0x3956c25bf348b538'u64, 0x59f111f1b605d019'u64, 0x923f82a4af194f9b'u64, 0xab1c5ed5da6d8118'u64,
  0xd807aa98a3030242'u64, 0x12835b0145706fbe'u64, 0x243185be4ee4b28c'u64, 0x550c7dc3d5ffb4e2'u64,
  0x72be5d74f27b896f'u64, 0x80deb1fe3b1696b1'u64, 0x9bdc06a725c71235'u64, 0xc19bf174cf692694'u64,
  0xe49b69c19ef14ad2'u64, 0xefbe4786384f25e3'u64, 0x0fc19dc68b8cd5b5'u64, 0x240ca1cc77ac9c65'u64,
  0x2de92c6f592b0275'u64, 0x4a7484aa6ea6e483'u64, 0x5cb0a9dcbd41fbd4'u64, 0x76f988da831153b5'u64,
  0x983e5152ee66dfab'u64, 0xa831c66d2db43210'u64, 0xb00327c898fb213f'u64, 0xbf597fc7beef0ee4'u64,
  0xc6e00bf33da88fc2'u64, 0xd5a79147930aa725'u64, 0x06ca6351e003826f'u64, 0x142929670a0e6e70'u64,
  0x27b70a8546d22ffc'u64, 0x2e1b21385c26c926'u64, 0x4d2c6dfc5ac42aed'u64, 0x53380d139d95b3df'u64,
  0x650a73548baf63de'u64, 0x766a0abb3c77b2a8'u64, 0x81c2c92e47edaee6'u64, 0x92722c851482353b'u64,
  0xa2bfe8a14cf10364'u64, 0xa81a664bbc423001'u64, 0xc24b8b70d0f89791'u64, 0xc76c51a30654be30'u64,
  0xd192e819d6ef5218'u64, 0xd69906245565a910'u64, 0xf40e35855771202a'u64, 0x106aa07032bbd1b8'u64,
  0x19a4c116b8d2d0c8'u64, 0x1e376c085141ab53'u64, 0x2748774cdf8eeb99'u64, 0x34b0bcb5e19b48a8'u64,
  0x391c0cb3c5c95a63'u64, 0x4ed8aa4ae3418acb'u64, 0x5b9cca4f7763e373'u64, 0x682e6ff3d6b2b8a3'u64,
  0x748f82ee5defb2fc'u64, 0x78a5636f43172f60'u64, 0x84c87814a1f0ab72'u64, 0x8cc702081a6439ec'u64,
  0x90befffa23631e28'u64, 0xa4506cebde82bde9'u64, 0xbef9a3f7b2c67915'u64, 0xc67178f2e372532b'u64,
  0xca273eceea26619c'u64, 0xd186b8c721c0c207'u64, 0xeada7dd6cde0eb1e'u64, 0xf57d4f7fee6ed178'u64,
  0x06f067aa72176fba'u64, 0x0a637dc5a2c898a6'u64, 0x113f9804bef90dae'u64, 0x1b710b35131c471b'u64,
  0x28db77f523047d84'u64, 0x32caab7b40c72493'u64, 0x3c9ebe0a15c9bebc'u64, 0x431d67c49c100d4c'u64,
  0x4cc5d4becb3e42b6'u64, 0x597f299cfc657e2a'u64, 0x5fcb6fab3ad6faec'u64, 0x6c44198c4a475817'u64]

proc sha512Block(s: var Sha512; p: ptr UncheckedArray[byte]) =
  var w: array[80, uint64]
  for i in 0 ..< 16:
    var v = 0'u64
    for k in 0 ..< 8: v = (v shl 8) or uint64(p[8*i + k])
    w[i] = v
  for i in 16 ..< 80:
    let s0 = rotr64(w[i-15], 1) xor rotr64(w[i-15], 8) xor (w[i-15] shr 7)
    let s1 = rotr64(w[i-2], 19) xor rotr64(w[i-2], 61) xor (w[i-2] shr 6)
    w[i] = w[i-16] + s0 + w[i-7] + s1
  var a = s.h[0]
  var b = s.h[1]
  var c = s.h[2]
  var d = s.h[3]
  var e = s.h[4]
  var f = s.h[5]
  var g = s.h[6]
  var h = s.h[7]
  for i in 0 ..< 80:
    let t1 = h + (rotr64(e, 14) xor rotr64(e, 18) xor rotr64(e, 41)) + ((e and f) xor ((not e) and g)) +
             sha512K[i] + w[i]
    let t2 = (rotr64(a, 28) xor rotr64(a, 34) xor rotr64(a, 39)) + ((a and b) xor (a and c) xor (b and c))
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
  s.h[0] += a
  s.h[1] += b
  s.h[2] += c
  s.h[3] += d
  s.h[4] += e
  s.h[5] += f
  s.h[6] += g
  s.h[7] += h

proc initSha512(): Sha512 =
  Sha512(h: [0x6a09e667f3bcc908'u64, 0xbb67ae8584caa73b'u64, 0x3c6ef372fe94f82b'u64,
             0xa54ff53a5f1d36f1'u64, 0x510e527fade682d1'u64, 0x9b05688c2b3e6c1f'u64,
             0x1f83d9abfb41bd6b'u64, 0x5be0cd19137e2179'u64])

proc finishSha512(s: var Sha512): string =
  let bits = s.total * 8
  var pad: array[144, byte]
  pad[0] = 0x80
  let padLen = (if s.used < 112: 112 - s.used else: 240 - s.used)
  # (a 128-bit length: its top 64 bits stay 0)
  for i in 0 ..< 8: pad[padLen + 8 + i] = byte((bits shr (56 - 8 * i)) and 0xFF)
  feed(s, cast[ptr UncheckedArray[byte]](addr pad[0]), padLen + 16, 128, sha512Block)
  for w in s.h: result.add toHex(w)    # (16 digits: a uint64's)

# ---- several at once -----------------------------------------------------------------------------------

proc initHasher*(kinds: set[HashKind]): Hasher =
  ## A hasher of the checksums `kinds`, nothing given yet.
  result.kinds = kinds
  result.crc = 0xFFFFFFFF'u32
  if hkMd5 in kinds: result.md5 = initMd5()
  if hkSha1 in kinds: result.sha1 = initSha1()
  if hkSha256 in kinds: result.sha256 = initSha256()
  if hkSha512 in kinds: result.sha512 = initSha512()

proc update*(h: var Hasher; data: ptr UncheckedArray[byte]; n: int) =
  ## The `n` bytes at `data`, after what came before.
  if n <= 0: return
  if hkCrc32 in h.kinds: h.crc = crcUpdate(h.crc, data, n)
  if hkMd5 in h.kinds: feed(h.md5, data, n, 64, md5Block)
  if hkSha1 in h.kinds: feed(h.sha1, data, n, 64, sha1Block)
  if hkSha256 in h.kinds: h.sha256.update(toOpenArray(data, 0, n - 1))
  if hkSha512 in h.kinds: feed(h.sha512, data, n, 128, sha512Block)

proc update*(h: var Hasher; data: openArray[char]) =
  ## The bytes of `data` (a string), after what came before.
  if data.len > 0: h.update(cast[ptr UncheckedArray[byte]](unsafeAddr data[0]), data.len)

proc finish*(h: var Hasher): array[HashKind, string] =
  ## Each checksum asked for, in lower-case hex digits ("" for the others); `h` is used up.
  if hkCrc32 in h.kinds: result[hkCrc32] = toHex(int64(h.crc xor 0xFFFFFFFF'u32), 8).toLowerAscii
  if hkMd5 in h.kinds: result[hkMd5] = finishMd5(h.md5).toLowerAscii
  if hkSha1 in h.kinds: result[hkSha1] = finishSha1(h.sha1).toLowerAscii
  if hkSha256 in h.kinds: result[hkSha256] = h.sha256.finish().toHex
  if hkSha512 in h.kinds: result[hkSha512] = finishSha512(h.sha512).toLowerAscii

proc hashHex*(kind: HashKind; data: openArray[char]): string =
  ## The checksum `kind` of `data`, in lower-case hex digits.
  var h = initHasher({kind})
  h.update(data)
  h.finish()[kind]

proc hashKindsOf*(hex: string): set[HashKind] =
  ## The checksums a hex string -- pasted from a download page -- may be, by its length (8: CRC-32,
  ## 32: MD5, 40: SHA-1, 64: SHA-256, 128: SHA-512); none when it is not one.
  var n = 0
  for c in hex:
    if c in HexDigits: inc n
    elif c notin Whitespace and c != ':' and c != '-': return {}
  case n
  of 8: {hkCrc32}
  of 32: {hkMd5}
  of 40: {hkSha1}
  of 64: {hkSha256}
  of 128: {hkSha512}
  else: {}

proc sameHash*(a, b: string): bool =
  ## The two are the same checksum, written either way: case, spaces, colons and dashes left out
  ## ("AB:CD ..." and "abcd..."). False when either has no digits.
  proc digits(s: string): string =
    for c in s:
      if c in HexDigits: result.add c.toLowerAscii
  let x = digits(a)
  x.len > 0 and x == digits(b)

# ---- a file's, while the window goes on ----------------------------------------------------------------

const ChunkLen = 1 shl 20

type
  HashShared = object
    path: array[4096, char]
    kinds: set[HashKind]
    done, failed, cancelled: bool
    read: int64
    hex: array[HashKind, array[129, char]]
    err: array[256, char]

  FileHashJob* = ref object
    ## A file's checksums being worked out (`newFileHashJob`; `update` once a frame). `cancel` one
    ## not `finished` before letting it go: its thread is waited for there.
    path*: string                    ## the file
    kinds*: set[HashKind]            ## the checksums asked for
    size*: int64                     ## its bytes
    read*: int64                     ## the bytes read so far
    finished*: bool                  ## all read: `results` are there (or `error`)
    results*: array[HashKind, string]  ## each asked for, in lower-case hex digits
    error*: string                   ## why it could not be read ("" if it was)
    sh: ptr HashShared
    when compileOption("threads") and not defined(wasm):
      th: Thread[ptr HashShared]
      started: bool
    else:
      f: File
      h: Hasher
      opened: bool

proc putC(dst: var openArray[char]; s: string) =
  let n = min(s.len, dst.len - 1)
  for i in 0 ..< n: dst[i] = s[i]
  dst[n] = '\0'

proc getC(src: openArray[char]): string =
  for c in src:
    if c == '\0': break
    result.add c

when compileOption("threads") and not defined(wasm):
  proc hashWork(sh: ptr HashShared) {.thread.} =
    var h = initHasher(sh.kinds)
    var f: File
    if not open(f, getC(sh.path), fmRead):
      putC(sh.err, "cannot open it")
      atomicStoreN(addr sh.failed, true, ATOMIC_RELEASE)
      atomicStoreN(addr sh.done, true, ATOMIC_RELEASE)
      return
    var buf = newString(ChunkLen)
    try:
      while not atomicLoadN(addr sh.cancelled, ATOMIC_ACQUIRE):
        let n = f.readBuffer(addr buf[0], ChunkLen)
        if n > 0: h.update(cast[ptr UncheckedArray[byte]](addr buf[0]), n)
        atomicStoreN(addr sh.read, atomicLoadN(addr sh.read, ATOMIC_RELAXED) + int64(n), ATOMIC_RELEASE)
        if n < ChunkLen: break
      let r = h.finish()
      for k in HashKind: putC(sh.hex[k], r[k])
    except CatchableError as e:
      putC(sh.err, e.msg)
      atomicStoreN(addr sh.failed, true, ATOMIC_RELEASE)
    f.close()
    atomicStoreN(addr sh.done, true, ATOMIC_RELEASE)

proc newFileHashJob*(path: string; kinds: set[HashKind] = {hkSha256}): FileHashJob =
  ## Starts working out `kinds` of the file `path` (all of them read once, together).
  result = FileHashJob(path: path, kinds: kinds)
  try: result.size = getFileSize(path) except CatchableError: discard
  result.sh = createShared(HashShared)
  putC(result.sh.path, path)
  result.sh.kinds = kinds
  when compileOption("threads") and not defined(wasm):
    result.started = startThread(result.th, hashWork, result.sh)
    if not result.started: hashWork(result.sh)          # (0.99.59: no thread: here, now)

proc wrapUp(j: FileHashJob) =
  when compileOption("threads") and not defined(wasm):
    if j.started:
      joinThread(j.th)
      j.started = false
  j.finished = true
  if j.sh.cancelled: j.error = "cancelled"
  elif j.sh.failed: j.error = getC(j.sh.err)
  else:
    for k in j.kinds: j.results[k] = getC(j.sh.hex[k])
  j.read = j.sh.read
  freeShared(j.sh)
  j.sh = nil

proc update*(j: FileHashJob; budgetMs = 8) =
  ## Once a frame: how far it got (`read`), and when it is done its `results`. Without threads
  ## (the web) the file is read here, about `budgetMs` milliseconds a frame.
  if j == nil or j.finished or j.sh == nil: return
  when compileOption("threads") and not defined(wasm):
    j.read = atomicLoadN(addr j.sh.read, ATOMIC_ACQUIRE)
    if atomicLoadN(addr j.sh.done, ATOMIC_ACQUIRE): j.wrapUp()
  else:
    if not j.opened:
      j.h = initHasher(j.kinds)
      if not open(j.f, j.path, fmRead):
        putC(j.sh.err, "cannot open it")
        j.sh.failed = true
        j.wrapUp()
        return
      j.opened = true
    let deadline = getMonoTime() + initDuration(milliseconds = budgetMs)
    var buf = newString(ChunkLen)
    while true:
      let n = j.f.readBuffer(addr buf[0], ChunkLen)
      if n > 0: j.h.update(cast[ptr UncheckedArray[byte]](addr buf[0]), n)
      j.sh.read += int64(n)
      j.read = j.sh.read
      if n < ChunkLen:
        j.f.close()
        let r = j.h.finish()
        for k in HashKind: putC(j.sh.hex[k], r[k])
        j.wrapUp()
        return
      if getMonoTime() > deadline: return

proc progressOf*(j: FileHashJob): float =
  ## How much of the file is read, 0.0 .. 1.0.
  if j == nil: 0.0
  elif j.finished: 1.0
  elif j.size <= 0: 0.0
  else: min(1.0, j.read.float / j.size.float)

proc cancel*(j: FileHashJob) =
  ## Stops it (its thread ends at its next piece of the file).
  if j == nil or j.finished or j.sh == nil: return
  when compileOption("threads") and not defined(wasm):
    atomicStoreN(addr j.sh.cancelled, true, ATOMIC_RELEASE)
  else:
    if j.opened: j.f.close()
    j.sh.cancelled = true
  j.wrapUp()

proc fileHash*(path: string; kind = hkSha256): string =
  ## The checksum `kind` of the file `path`, read now (lower-case hex digits; "" when it cannot be
  ## read). For a big file in a window, `newFileHashJob`.
  var f: File
  if not open(f, path, fmRead): return ""
  var h = initHasher({kind})
  var buf = newString(ChunkLen)
  try:
    while true:
      let n = f.readBuffer(addr buf[0], ChunkLen)
      if n > 0: h.update(cast[ptr UncheckedArray[byte]](addr buf[0]), n)
      if n < ChunkLen: break
  finally: f.close()
  h.finish()[kind]
