## A cache that keeps the most recently used (0.97): when it is full, what was used longest ago
## goes -- not everything at once, as a table emptied past its size would (then a feed of
## thousands of posts would wrap and shape every line on the screen again, now and then, each
## time it filled). The kit's caches of text wrapped and shaped are these.
##
## .. code-block:: nim
##   var widths = initLru[string, int](1000)
##   let w = widths.lookup("Hello")          # nil: not kept (or gone); else the kept value, now the newest
##   if w == nil: discard widths.put("Hello", measure("Hello"))
##
## Finding, adding and dropping take the same time however many it keeps. A key is kept once (its
## index holds only its place), so a long text used as a key costs its own length, not twice.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/hashes

type
  LruCache*[K, V] = object
    ## At most `cap` values, the oldest used dropped for a new one.
    cap: int
    keys: seq[K]
    vals: seq[V]
    hs: seq[Hash]
    prev, next: seq[int32]       # (the order of use: `head` the newest, `tail` the oldest)
    head, tail: int32
    slots: seq[int32]            # (an index of the entries by their keys' hashes, -1 empty)

proc initLru*[K, V](cap: int): LruCache[K, V] =
  ## An empty cache keeping at most `cap` (at least 1) values.
  result.cap = max(1, cap)
  result.head = -1
  result.tail = -1

proc len*[K, V](c: LruCache[K, V]): int {.inline.} = c.keys.len
  ## How many it keeps now.

proc capacity*[K, V](c: LruCache[K, V]): int {.inline.} = c.cap
  ## How many it keeps at most.

proc clear*[K, V](c: var LruCache[K, V]) =
  ## Nothing kept.
  c.keys.shrink(0)
  c.vals.shrink(0)
  c.hs.shrink(0)
  c.prev.shrink(0)
  c.next.shrink(0)
  c.slots.shrink(0)
  c.head = -1
  c.tail = -1

proc mask[K, V](c: LruCache[K, V]): int {.inline.} = c.slots.len - 1

proc find[K, V](c: LruCache[K, V]; k: K; h: Hash): int =
  ## (the slot holding `k`, or -1)
  if c.slots.len == 0: return -1
  var s = int(h) and c.mask
  while true:
    let e = c.slots[s]
    if e < 0: return -1
    if c.hs[e] == h and c.keys[e] == k: return s
    s = (s + 1) and c.mask

proc unlink[K, V](c: var LruCache[K, V]; e: int32) =
  let p = c.prev[e]
  let n = c.next[e]
  if p >= 0: c.next[p] = n else: c.head = n
  if n >= 0: c.prev[n] = p else: c.tail = p

proc pushFront[K, V](c: var LruCache[K, V]; e: int32) =
  c.prev[e] = -1
  c.next[e] = c.head
  if c.head >= 0: c.prev[c.head] = e
  c.head = e
  if c.tail < 0: c.tail = e

proc removeSlot[K, V](c: var LruCache[K, V]; s: int) =
  ## (slot `s` emptied, the ones after it moved back where their hashes want them: linear
  ## probing's deletion, no tombstones)
  var i = s
  var j = s
  c.slots[i] = -1
  while true:
    j = (j + 1) and c.mask
    let e = c.slots[j]
    if e < 0: return
    let want = int(c.hs[e]) and c.mask
    # (moved back when its wanted slot is not cyclically within (i, j])
    if (if i <= j: (want <= i or want > j) else: (want <= i and want > j)):
      c.slots[i] = e
      c.slots[j] = -1
      i = j

proc lookup*[K, V](c: var LruCache[K, V]; k: K): ptr V =
  ## The value kept for `k` (now the most recently used), nil when none is. The pointer holds
  ## until the next `put`.
  let s = c.find(k, hash(k))
  if s < 0: return nil
  let e = c.slots[s]
  if e != c.head:
    c.unlink(e)
    c.pushFront(e)
  addr c.vals[e]

proc contains*[K, V](c: LruCache[K, V]; k: K): bool = c.find(k, hash(k)) >= 0
  ## A value is kept for `k` (its place in the order of use unchanged).

proc put*[K, V](c: var LruCache[K, V]; k: K; v: sink V): ptr V =
  ## `v` kept for `k`, the most recently used; when full, the one used longest ago dropped for
  ## it. The kept value (holds until the next `put`).
  let h = hash(k)
  if c.slots.len == 0:
    var n = 16
    while n < 2 * c.cap: n *= 2
    c.slots = newSeq[int32](n)
    for x in c.slots.mitems: x = -1
  let s = c.find(k, h)
  if s >= 0:
    let e = c.slots[s]
    c.vals[e] = v
    if e != c.head:
      c.unlink(e)
      c.pushFront(e)
    return addr c.vals[e]
  var e: int32
  if c.keys.len < c.cap:
    e = int32(c.keys.len)
    c.keys.add k
    c.vals.add v
    c.hs.add h
    c.prev.add -1
    c.next.add -1
  else:
    # (the oldest: its entry taken over)
    e = c.tail
    c.removeSlot(c.find(c.keys[e], c.hs[e]))
    c.unlink(e)
    c.keys[e] = k
    c.vals[e] = v
    c.hs[e] = h
  var t = int(h) and c.mask
  while c.slots[t] >= 0: t = (t + 1) and c.mask
  c.slots[t] = e
  c.pushFront(e)
  addr c.vals[e]

proc slot*[K, V](c: var LruCache[K, V]; k: K): ptr V =
  ## (0.99.5) The entry for `k`, now the most recently used, to be written in place: the value
  ## kept for `k` when there is one; else a new entry's (empty) or, when full, the one used
  ## longest ago taken over with its value as it was -- its strings' and seqs' room reused, so a
  ## full cache made to keep something new allocates nothing. Holds until the next `put`.
  let h = hash(k)
  if c.slots.len == 0:
    var n = 16
    while n < 2 * c.cap: n *= 2
    c.slots = newSeq[int32](n)
    for x in c.slots.mitems: x = -1
  let s = c.find(k, h)
  var e: int32
  if s >= 0:
    e = c.slots[s]
    if e != c.head:
      c.unlink(e)
      c.pushFront(e)
    return addr c.vals[e]
  if c.keys.len < c.cap:
    e = int32(c.keys.len)
    c.keys.add k
    c.vals.setLen(c.vals.len + 1)
    c.hs.add h
    c.prev.add -1
    c.next.add -1
  else:
    e = c.tail
    c.removeSlot(c.find(c.keys[e], c.hs[e]))
    c.unlink(e)
    c.keys[e] = k
    c.hs[e] = h
  var t = int(h) and c.mask
  while c.slots[t] >= 0: t = (t + 1) and c.mask
  c.slots[t] = e
  c.pushFront(e)
  addr c.vals[e]

proc del*[K, V](c: var LruCache[K, V]; k: K) =
  ## The value for `k` dropped (its entry the next one taken).
  let s = c.find(k, hash(k))
  if s < 0: return
  let e = c.slots[s]
  c.removeSlot(s)
  c.unlink(e)
  # (the last entry moved into its place: the arrays stay without holes)
  let last = int32(c.keys.high)
  if e != last:
    let ls = c.find(c.keys[last], c.hs[last])
    c.keys[e] = move c.keys[last]
    c.vals[e] = move c.vals[last]
    c.hs[e] = c.hs[last]
    c.prev[e] = c.prev[last]
    c.next[e] = c.next[last]
    if c.prev[e] >= 0: c.next[c.prev[e]] = e else: c.head = e
    if c.next[e] >= 0: c.prev[c.next[e]] = e else: c.tail = e
    c.slots[ls] = e
  c.keys.shrink(last)
  c.vals.shrink(last)
  c.hs.shrink(last)
  c.prev.shrink(last)
  c.next.shrink(last)

proc popOldest*[K, V](c: var LruCache[K, V]): tuple[k: K; v: V] =
  ## The one used longest ago, taken out (a cache kept under a budget of its own: bytes).
  doAssert c.tail >= 0, "an empty cache"
  let e = c.tail
  result = (c.keys[e], c.vals[e])
  c.del(result.k)

iterator pairs*[K, V](c: LruCache[K, V]): (K, V) =
  ## What it keeps, the most recently used first.
  var e = c.head
  while e >= 0:
    yield (c.keys[e], c.vals[e])
    e = c.next[e]
