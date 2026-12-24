## `sort` for the kit's own lists (0.99.48): `std/algorithm`'s, and in a tiny build
## (`retrokit tiny`) one merge sort for every type -- it moves the elements' bytes and asks the
## type's own comparison --, where `std/algorithm` writes a sort of its own, 1.2 KB, for each type.
## Both keep the order of equal elements.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

when not defined(js):
  type
    Compare = proc (a, b, by: pointer): int {.nimcall.}
    Bytes = ptr UncheckedArray[byte]

  proc sortBytes(p: pointer; n, size: int; compare: Compare; by: pointer) =
    # (runs of 1, 2, 4... merged from one room to the other)
    if n < 2: return
    let room = alloc(n * size)
    var src = cast[Bytes](p)
    var dst = cast[Bytes](room)
    var run = 1
    while run < n:
      var lo = 0
      while lo < n:
        let mid = min(lo + run, n)
        let hi = min(mid + run, n)
        var i = lo
        var j = mid
        for k in lo ..< hi:
          let left = i < mid and (j >= hi or compare(addr src[i * size], addr src[j * size], by) <= 0)
          copyMem(addr dst[k * size], addr src[(if left: i else: j) * size], size)
          if left: inc i else: inc j
        lo = hi
      swap(src, dst)
      run *= 2
    if cast[pointer](src) != p: copyMem(p, src, n * size)
    dealloc(room)

  proc sortOnce*[T](a: var openArray[T]; compare: proc (x, y: T): int {.nimcall.}) =
    ## `a` put in order in place, equal elements as they stood: the one sort for every type.
    type Asked = proc (x, y: T): int {.nimcall.}
    if a.len > 1:
      sortBytes(addr a[0], a.len, sizeof(T),
                proc (x, y, by: pointer): int {.nimcall.} =
                  cast[Asked](by)(cast[ptr T](x)[], cast[ptr T](y)[]),
                cast[pointer](compare))

when defined(retroTiny) and not defined(js):
  proc sort*[T](a: var openArray[T]; compare: proc (x, y: T): int {.nimcall.}) {.inline.} = sortOnce(a, compare)
    ## `a` put in order in place, equal elements as they stood.
  proc sort*[T](a: var openArray[T]) =
    ## ... from the smallest up.
    sortOnce(a, proc (x, y: T): int {.nimcall.} = (if x < y: -1 elif y < x: 1 else: 0))
else:
  from std/algorithm import sort
  export sort
