## A tiny program with work on threads of its own (0.99.49, Waraq: "tiny is single-threaded" -- it
## is not): two of Nim's threads and a job of the kit's pool each count for a while; the window stays
## empty until all three are done, then says so. `tests/android/tiny.sh` looks for its words. (Not in
## tests/: programs there never read the system's font, the only one a tiny program has.)
##
##   retroapk tools/tinythreads.nim --tiny
##   retrokit tiny tools/tinythreads.nim && ./tinythreads
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import retroui
import retroui/jobs

const Rounds = 20_000_000
var
  sums: array[2, int]
  threads: array[2, Thread[int]]
  ended: array[2, bool]

proc count(from0: int): int =
  for i in 0 ..< Rounds: result = (result * 31 + from0 + i) and 0xFFFFFF

proc work(k: int) {.thread.} =
  sums[k] = count(k)
  atomicStoreN(addr ended[k], true, ATOMIC_RELEASE)

let mainThread = getThreadId()
for k in 0 .. 1: createThread(threads[k], work, k)
let counted = job(proc (): tuple[sum, thread: int] {.gcsafe.} = (count(2), getThreadId()))

app "Tiny threads", 320, 160:
  let both = atomicLoadN(addr ended[0], ATOMIC_ACQUIRE) and atomicLoadN(addr ended[1], ATOMIC_ACQUIRE)
  if both and counted.done and counted.value.thread != mainThread:
    heading "Two threads and a job are done"
    for k in 0 .. 1: label "Thread " & $(k + 1) & ": " & $sums[k]
    label "The job: " & $counted.value.sum
  else: wakeIn(50)
