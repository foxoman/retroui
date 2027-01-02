# Four leaks in Nim 2.2 (ORC), an overflow, a cut letter, a read after free and two leaks in Nim 2.4, a race in std/times, a local made of a C global, ready to report

Retro Nim UI works around the leaks (see `tools/writecheck.py`, `tools/addcheck.py` and
AGENTS.md) and the cut letter (`import std/unicode except strip`, kept by
`tests/test_hardening.nim`), but they belong in Nim itself, as does the
overflow. Each report
below is what goes on https://github.com/nim-lang/Nim/issues: the
program, what it prints, what it should print. They are seen with Nim 2.2.6 (Linux, amd64), `--mm:orc`
(the default), with and without `-d:useMalloc`, in debug and release.

**Nim 2.4.4** (0.99.27: each program below built with clang's AddressSanitizer and
UndefinedBehaviorSanitizer, `-d:useMalloc`, on 2.4.2 and 2.4.4): 1 is fixed there (`made 10,
freed 10` both times: nim-lang/Nim#26845); 3 too (`inf`, no overflow); 5 in part -- the two
`if` cases free what they made, the loop's does not (`made 10, freed 0`); 6, 7, 8 and 9 are as
they were. The kit needs 2.4.4 since 0.99.31: the return check that kept 1 away (its tool) went
with Nim 2.2; `tools/writecheck.py` (5, the loop) and `tools/addcheck.py` (7) stay.

---

## 1. `return x` after `result` was set does not free the old `result`

**Title:** ORC: `return expr` leaks the value already in `result`

A proc that sets `result` and then leaves with `return x` (where `x` is
not `result` itself: `nil`, another value, or a call that takes `result`)
never destroys what `result` held. Strings, seqs and refs alike.

```nim
type R = ref object
  data: seq[int]
var made, freed = 0
proc `=destroy`(x: typeof(R()[])) =
  inc freed
  `=destroy`(x.data)
proc mk(): R =
  inc made
  R(data: newSeq[int](10))
proc same(r: R): R = r
proc a(n: int): R =
  result = mk()
  if n > 0: return nil            # (the R in result is never freed)
proc b(n: int): R =
  result = mk()
  return same(result)             # (nor here)
for i in 0 ..< 10: discard a(1)
echo "return nil after result:    made ", made, ", freed ", freed
made = 0; freed = 0
for i in 0 ..< 10: discard b(1)
echo "return f(result):           made ", made, ", freed ", freed
```

`nim c -r leak1.nim` prints:

```
return nil after result:    made 10, freed 0
return f(result):           made 10, freed 0
```

Expected: `freed 10` both times. The same happens with `result = "..."`
then `return ""`, and with `result = newSeq...` then `return @[]`
(AddressSanitizer reports the old buffers as leaked).

Writing it as `result = nil; return` (or `result = same(result); return`)
frees the old value: the problem is only in how `return x` is lowered
(`result = x` is not treated as an assignment over a live value).

---

## 2. A proc that raises after filling `result` leaks it when the caller assigns into an existing variable

**Title:** ORC: `v = f()` leaks f's partly built result when f raises

When `f` has put something in `result` and then raises, and the call is
`v = f()` (an existing variable, not `let v = f()`), what `f` put in
`result` is never destroyed.

```nim
proc fail() {.noreturn.} = raise newException(ValueError, "x")
proc text(n: int): string =
  result = "abc" & $n & "defghijklmnopqrstuvwxyz"
  if n > 0: fail()
proc filled(n: int): seq[string] =
  for i in 0 ..< 3:
    result.add "item " & $i & " of a list long enough"
    if i == 1 and n > 0: fail()
for round in 0 ..< 10:
  var s = "before"
  try: s = text(1)
  except ValueError: discard
  var q = @["before"]
  try: q = filled(1)
  except ValueError: discard
```

```
nim c -r --cc:clang -d:useMalloc --debugger:native \
  --passC:-fsanitize=address --passL:-fsanitize=address leak2.nim
```

AddressSanitizer:

```
Direct leak of 360 byte(s) in 10 object(s) allocated from:
    #0 malloc
    #1 system::allocImpl  lib/system/mm/malloc.nim:5
    #2 allocSharedImpl    lib/system/mm/malloc.nim:34
    #3 rawNewString       lib/system/strs_v2.nim:39
    #4 leak2::text(int)   leak2.nim:3
    #5 NimMainModule      leak2.nim:11
SUMMARY: AddressSanitizer: ... leaked
```

(and the strings `filled` added, likewise). Expected: nothing leaked.
It does not leak when the result is a `ref` destroyed by its `=destroy`,
nor with `let s = text(1)`.

The kit's workaround: fill a local variable and move it into `result` at
the end (`var r: T; ...; result = move r`), so nothing is in `result` when
an exception leaves the proc.

---

## 3. `parseFloat` (and `parseJson`) overflow a signed integer on a long exponent

**Title:** parseFloat: a long exponent is signed integer overflow (undefined behaviour in C)

```nim
import std/[strutils, json]
echo parseFloat("1e99999999999999999999")
echo parseJson("[1e99999999999999999999]")
```

```
nim c -r --cc:clang -d:release --passC:-fsanitize=undefined --passL:-fsanitize=undefined ub.nim
```

```
@psystem.nim.c: runtime error: signed integer overflow: 999999999999999999 * 10
  cannot be represented in type 'NI' (aka 'long')
inf
[inf]
```

`nimParseBiggestFloat` (lib/system/strmantle.nim) adds up the exponent's
digits in an `int` (`exponent = exponent * 10 + ...`) with no limit; C
compilers may do anything with the overflow (here it happens to give
`inf`). Any JSON from outside (a glTF model, a web service's answer) can
carry such a number. Expected: the exponent stops growing once it is past
what a float can hold (as `strtod` does). libFuzzer found it in a glTF
model (`tests/fuzz/libfuzz.nim`, `-d:fuzzTarget=gltf`).

---

## 4. `unicode.strip` cuts the last letter when its last byte is 0x85 or 0xA0

**Title:** std/unicode: `strip` drops the last byte of a line ending in a
3- or 4-byte letter whose last byte is 0x85 or 0xA0

```nim
import std/unicode
for s in ["ภาษาไทย ภ", "†", "丠", "\u{10F005}"]:
  let t = s.strip
  echo s.len, " -> ", t.len, " valid: ", t.validateUtf8 == -1
```

```
nim c -r strip.nim
```

```
25 -> 24 valid: false
3 -> 2 valid: false
3 -> 2 valid: false
4 -> 3 valid: false
```

The trailing loop (lib/pure/unicode.nim, `strip`) walks back from the
last byte and reads it as a letter of its own: 0x85 and 0xA0 are U+0085
and U+00A0, both in `unicodeSpaces`, so the byte goes. A two-byte letter
(Å, the Arabic meem) is read right; a longer one -- Thai ภ (U+0E20), †
(U+2020), one Chinese character in 32, the private-use letters of icon
fonts -- loses its last byte, and the line is no longer UTF-8. And it is
the `strip` a module that imports `std/[strutils, unicode]` calls: a plain
`s.strip` picks it over strutils'. Expected: each letter kept whole (walk
back over the continuation bytes, 0x80..0xBF, to the letter's first byte
before reading it). Found when the driver's tree of the control gallery
was not UTF-8 (a pixel icon's name, U+10F005, cut).

---

## 5. A `var` given a value in a branch or a loop is not freed when it is given another

**Title:** ORC: a variable declared without a value, set in an `if` or a
loop, leaks that value when it is assigned again

`var x: T` (no value), given one in an `if` without an `else`, a `case`,
a `try`, or filled in a loop (`x.add`), and then assigned again in the
block it was declared in: the second assignment copies over the first
without destroying it. `result` does the same.

```nim
type R = ref object
  data: seq[int]
var made, freed = 0
proc `=destroy`(x: typeof(R()[])) =
  inc freed
  `=destroy`(x.data)
proc mk(): R =
  inc made
  R(data: newSeq[int](10))

proc inBranch(n: int) =
  var x: R
  if n > 0: x = mk()
  x = mk()                        # (the first R is never freed)

proc inLoop(n: int) =
  var xs: seq[R]
  for i in 0 ..< n: xs.add mk()
  xs = @[]                        # (nor the ones the loop added)

proc inResult(n: int): R =
  if n > 0: result = mk()
  result = mk()                   # (nor here)

proc withValue(n: int) =
  var x: R = nil
  if n > 0: x = mk()
  x = mk()                        # (freed: x had a value from the start)

for i in 0 ..< 10: inBranch(1)
echo "var given in an if, then again:  made ", made, ", freed ", freed
made = 0; freed = 0
for i in 0 ..< 10: inLoop(1)
echo "var filled in a loop, then given: made ", made, ", freed ", freed
made = 0; freed = 0
for i in 0 ..< 10: discard inResult(1)
echo "result given in an if, then again: made ", made, ", freed ", freed
made = 0; freed = 0
for i in 0 ..< 10: withValue(1)
echo "the same with var x: R = nil:     made ", made, ", freed ", freed
```

`nim c -r leak5.nim` prints (Nim 2.2.6, and devel d61298c of
2026-11-11):

```
var given in an if, then again:  made 20, freed 10
var filled in a loop, then given: made 10, freed 0
result given in an if, then again: made 20, freed 10
the same with var x: R = nil:     made 20, freed 20
```

Expected: `freed 20`, `freed 10`, `freed 20`, `freed 20`. In the C code
the second assignment is a plain copy (`x = mk()`; for `xs = @[]`,
`xs.len = 0; xs.p = newSeqPayload(...)`) with no `eqdestroy` before it.

The cause looks to be `initVar` in compiler/sempass2.nim: an assignment
to a local that is not in `a.init` gets `nfFirstWrite` (when it is in the
block the local was declared in), and injectdestructors.nim's `genSink`
then turns it into a bitwise copy. But `a.init` holds what is *surely*
initialized, so after `if n > 0: x = mk()` (no `else`) -- or after a loop,
which is taken as maybe never run -- `x` is not in it, and the next
assignment is taken for the first although the first may well have run.
A first write wants "surely not initialized yet" (no path has written
it), not "not surely initialized".

Retro Nim UI had some 70 of these (a chart's area points every frame, the
names a screen reader is given every frame, a picture's dash lists, a
whole picture opened to make a layer); `tools/writecheck.py` lists them,
and each now has its value where it is declared.

---

## 6. A thread that ends leaves ORC's cycle buffer behind

**Title:** ORC: each thread that registers a cycle candidate leaks the
collector's buffer for it when the thread ends

A thread that drops a reference of a type that can make cycles (ORC
registers it with its cycle collector) allocates the collector's
thread-local buffer of roots (`registerCycle`, `CellSeq` in
lib/system/orc.nim). When the thread ends the buffer is not given back:
about 4 KB a thread.

```nim
import std/[typedthreads, strutils]
type Node = ref object
  next: Node
  data: string
proc work() {.thread.} =
  var a = Node(data: "x")
  a.next = Node(next: a)     # (a cycle: its decrement registers it with ORC's collector)
  a = nil
proc rss(): int =
  for l in lines("/proc/self/status"):
    if l.startsWith("VmRSS:"): return parseInt(l.splitWhitespace[1])
var t: Thread[void]
let before = rss()
for i in 0 ..< 3000:
  createThread(t, work)
  joinThread(t)
echo "RSS grew ", rss() - before, " KB over 3000 threads"
```

```
RSS grew 12716 KB over 3000 threads
```

Expected: about what the same program grows without the cycle (`a.next =
...` taken out): 388 KB. Seen with Nim 2.2.6 and 2.4.2, `-d:useMalloc`
(the buffer is the collector's own, whatever allocates it). A buffer of
roots wants freeing when its thread ends, as the thread's heap is.

Retro Nim UI started a thread for each command run as the administrator
(`retroui/admin`): Retro DNS's random-input soak grew 1.5 MB a minute
where `pkexec` was there to run (`execCmdEx`'s process and streams are
such types). It keeps one thread for them all now; AGENTS.md says to use
the kit's lasting workers (`retroui/jobs`) rather than a thread a task.

---

## 7. Nim 2.4: `s.add s[^1] + x` reads the seq after it has moved

**Title:** `add`'s argument read from the seq's old memory once `add` has
made room (Nim 2.4.2)

`s.add e`, where `e` reads `s[^1]` (the backwards index, a call that
gives a pointer into `s`), is made as: the pointer taken, room made in
`s` -- which may move it --, then `e` worked out through the pointer, in
memory already given back. A sum of floats reads garbage (a Make Blend's
lengths along a path came out wrong now and then, with other programs
running); AddressSanitizer calls it a heap use after free. Nim 2.2.6 makes
`e` first and is right.

```nim
proc lengths() =
  var acc = @[0.0]
  for i in 1 .. 100: acc.add acc[^1] + 1.0
  echo acc[^1]
lengths()
```

```
$ nim c -r --cc:clang -d:useMalloc --passC:-fsanitize=address --passL:-fsanitize=address a.nim
ERROR: AddressSanitizer: heap-use-after-free ... in a::lengths
```

Expected: `100.0` (which Nim 2.2.6 prints). `acc.add(acc[acc.high] + 1.0)`
and `acc.add hypot(acc[^1], 1.0)` are made in the right order; an integer
sum is too (its overflow check makes it first). Retro Nim UI takes the
value into a `let` first; `tools/addcheck.py` lists every `add` that reads
its own seq from the end, and must say 0.

## 8. Nim 2.4: a string of a literal array in a `for`, its runes read, leaks a copy each time

**Title:** a copy of each string leaks when `for x in ["a", "b"]` reads `x.runes` (Nim 2.4.2)

A loop over an array written in the `for` itself (`for x in ["a", "b"]`) whose body goes
through the string with an iterator over an openArray -- `x.runes`, `for c in x.toOpenArray(...)`
-- copies the string from the program's read-only data to the heap, as for a change, and never
frees the copy: two strings a turn of the loop. Nim 2.2.6 copies nothing. A `const` array, a
`let` one or a seq do not leak, nor does `for c in x`, or `x` given to a proc that takes an
openArray.

```nim
import std/unicode
proc f() =
  for i in 0 ..< 1000:
    for line in ["one string", "two strings here"]:
      var n = 0
      for r in line.runes: inc n
      doAssert n > 0
f()
```

```
$ nim c -r --cc:clang -d:useMalloc --passC:-fsanitize=address --passL:-fsanitize=address a.nim
SUMMARY: AddressSanitizer: 44000 byte(s) leaked in 2000 allocation(s).
```

Expected: no leak (as Nim 2.2.6). Retro Nim UI puts such a list in a `let` (the nightly's
sanitizers found it in `tests/test_otshape.nim`; none of the kit's own code reads a literal
array's strings so).

---

## 9. Nim 2.4: a `ref object` -- or a tuple -- made with a field whose call raises is never freed

**Title:** the object of `Ref(a: f())`, and a string moved into `(s, f())`, leak when `f` raises
(ORC, Nim 2.4.2)

A `ref object`'s constructor allocates the object first and then works out its fields; when one
of them is a call that raises, the object already made is never freed. A reader that makes its
values as it reads -- `Value(kind: k, n: r.readInt())` -- leaks one at each damaged file it
refuses.

```nim
type Value = ref object
  name: string
  n: int

proc readInt(s: string): int =
  if s.len < 4: raise newException(ValueError, "the file ends early")
  s.len

proc read(s: string): Value =
  Value(name: "long", n: readInt(s))

for i in 0 ..< 1000:
  try: discard read("ab")
  except ValueError: discard
```

```
$ nim c -r --cc:clang -d:useMalloc --passC:-fsanitize=address --passL:-fsanitize=address a.nim
Direct leak of 40000 byte(s) in 1000 object(s) allocated from:
SUMMARY: AddressSanitizer: 40000 byte(s) leaked in 1000 allocation(s).
```

The same with a tuple: a string moved into it (its last use) before a later element's call
raises is never freed.

```nim
proc readInt(s: string): int =
  if s.len < 4: raise newException(ValueError, "the file ends early")
  s.len

proc read(s: string; items: var seq[(string, int)]) =
  let k = "key " & $s.len
  items.add (k, readInt(s))

var items: seq[(string, int)]
for i in 0 ..< 1000:
  try: read("ab", items)
  except ValueError: discard
```

```
SUMMARY: AddressSanitizer: 14000 byte(s) leaked in 1000 allocation(s).
```

Expected: no leak -- the fields worked out before the object is allocated, or what is already in
it freed when one raises. Retro Nim UI reads into a `let` first and makes the object or the tuple
from it (libFuzzer's leak check found both in the readers of the photo program's descriptors:
`retroui/psd`, 0.91).

## 10. `std/times`: local time on two threads at once races (C's `localtime`, not `localtime_r`)

**Title:** `times.local` is not thread-safe on POSIX: `getLocalOffsetAndDst` calls `localtime`

`getLocalOffsetAndDst` calls C's `localtime`, which returns one `struct tm` for the whole process:
two threads that ask for a local time at once write it as the other reads it. A date read on the
work's threads -- a zip archive's entries, a file's time -- may come out with the other thread's
offset.

```nim
import std/[times, typedthreads]

proc work() {.thread.} =
  for i in 0 ..< 20_000:
    discard fromUnix(i * 3600).local

var t: array[2, Thread[void]]
for x in t.mitems: createThread(x, work)
joinThreads(t)
```

```
$ nim c -r --cc:clang -d:useMalloc --debugger:native --passC:-fsanitize=thread --passL:-fsanitize=thread a.nim
WARNING: ThreadSanitizer: data race
    #0 localtime
    #1 times::getLocalOffsetAndDst(int64) lib/pure/times.nim:1349
```

Expected: no race -- `localtime_r` (`localtime_s` on Windows) into a `tm` of the caller's. Retro Nim
UI takes the local time under a lock where its threads ask for it (`retroui/zip`, 0.99.29: found by
ThreadSanitizer in the nightly run).

---

## 11. An `importc` variable declared in a proc is made a local of that name (nil)

**Title:** `var x {.importc: "name", header: "...".}: T` inside a proc declares a C local `name`, zeroed, instead of referring to the C global

At the top of a module, `var x {.importc: "kSome", header: "<h.h>".}: pointer` refers to the
header's global `kSome`. Written inside a proc, Nim declares a local `void* kSome;` in the
proc's C, sets it to nil and uses that -- the global is never read, and nothing warns.

```nim
proc getenvVar(): pointer =
  var env {.importc: "environ", header: "<unistd.h>".}: pointer
  env

echo getenvVar() == nil
```

```
$ nim c -r a.nim
true
```

Expected: `false` (the process's `environ`), as at the top of the module -- or an error that an
`importc` variable cannot be local. Retro Nim UI declared macOS' `kCFPreferencesAnyApplication`
so in 0.99.35: `CFPreferencesAppSynchronize(NULL)` crashed every app at its start (0.99.37:
declared outside the proc).

## 12. A long chain of `&` crashes the compiler on a small stack, without a word

**Title:** `const s = "a" & "b" & ...` of 200 literals overflows the compiler's stack at 1 MB (Windows' default): the compiler dies, no error

The compiler walks a chain of `&` -- a tree as deep as the chain is long -- by recursion, a few
kilobytes of stack a level. Linux's 8 MB stack takes a chain of 2,000 and more; Windows gives a
program 1 MB, and 200 literals are too many: `nim` ends with no message and no file made.

```nim
const s = "\x00\x01" &
  "\x01\x01" &
  # ... 200 of them
  "\xc7\x01"
echo s.len
```

```
$ ulimit -s 1024; nim check a.nim
Segmentation fault (exit 139)
$ ulimit -s 8192; nim check a.nim       # (and 1,200 of them)
(no error)
```

Expected: the same on any stack -- the tree walked without recursion, or an error saying the
expression is too deep. Retro Nim UI's Direct3D shaders, carried as bytes (0.99.37,
src/retroui/d3dbuilt.nim), were such chains: nothing built on Windows -- CI's tests, tools and
benchmarks all failed at the compile. 0.99.38 writes them as an array of pieces joined once by a
compile-time proc (`joined([...])`, tools/dxbc.nim); check a generated file with `ulimit -s 1024`
before trusting it on Windows.

## 13. A pragma after a list of names is the last name's alone, without a word

```nim
var a, b, c {.threadvar.}: seq[int]     # c is each thread's own; a and b are shared by all

proc count(): int =
  var x, y {.global.}: int              # y is kept; x starts at 0 again at each call
  inc x
  inc y
  x * 10 + y
discard count()
echo count()                            # 12
```

This is how the manual reads (a pragma belongs to its name), but `var a, b: T` gives the type to both, so
the eye reads the pragma the same way, and nothing warns: two threads then write one `seq`, and the heap
breaks somewhere else. Expected: a warning when some names of a list with one type have `{.threadvar.}`
or `{.global.}` and others have not. In Retro Nim UI (0.99.22 to 0.99.47) a stroke's lists were shared so:
two PDF pages with lines drawn at once lost lines or crashed. Each name has its own pragma now;
`tools/pragmacheck.py` finds the shape, in an app too.

## 14. A parameter read by an inner proc is copied whole at every call

```nim
proc last(s: seq[int]; at: int): int =
  proc ends(m: int): bool = m + 1 >= s.len      # reads `s`: the closure's environment gets a copy of it
  if ends(at): s[at] else: 0

let s = newSeq[int](1_000_000)
for i in 0 ..< 1000: discard last(s, i)          # 8 GB moved
```

`--mm:orc` keeps what an inner proc or a closure reads in an environment on the heap, and a list, a string or an object that
is a *parameter* is copied into it as the proc begins -- although the parameter outlives the call and the closure does not.
Nothing says so: not a warning, not `--hint:Performance`. The time of a loop over the letters of a text goes with the
square of its length.

Expected: a parameter captured by a closure that does not escape kept as a cursor, or a performance hint. In Retro Nim UI (to
0.99.58) a justified Arabic page copied all its letters for each letter asked of -- the sample book of eight pages took three
and a half minutes, 3.8 seconds since --, a raw photo's decoder its whole file for each tile, a photo's filter the whole
picture. The cure is a line at the proc's start, where the closure ends before the proc does:

```nim
  let s {.cursor.} = s
```

`python3 tools/closurecopies.py program.nim` finds them in the generated C, an app's too.

## 15. `writeFile` on a full disk leaves an empty file, without a word

```nim
writeFile("/full/settings.tmp", "volume=7\n")       # no error: nothing was written yet but to C's buffer
moveFile("/full/settings.tmp", "/full/settings")     # an empty file takes the good one's place
```

`write` and `writeBuffer` see an error only when C's buffer (4 KB) runs over; the rest is written as the file is closed, and `close` drops what
`fclose` says (`discard c_fclose(f)`), as `flushFile` does with `fflush`. So does `copyFile` on Linux and Android with a copy's last
words, and `moveFile` and `moveDir` to another disk, which are that copy and then the original deleted.

Expected: `close` in `writeFile` and `copyFile` raising `IOError`, `flushFile` too. In Retro Nim UI (to 0.99.58) settings were lost on a
full phone while `saveSettings` answered true. `retroui/wholefile` looks at the size of what was written and at what `fflush` says.

## 16. After an exception nobody caught, the exit procs run in the error mode: the first, in part

```nim
import std/exitprocs
proc words(n: int): string =
  if n > 5: raise newException(ValueError, "no")
  "kept " & $n
addExitProc(proc () = echo "first: ", words(1))
addExitProc(proc () = echo "second: ", words(2))
discard words(9)                          # "Error: unhandled exception: no [ValueError]" -- and neither line
```

With `--exceptions:goto`, the default, `nimTestErrorFlag` says what was not caught and calls `exit` with `nimInErrorMode` still on: every
proc that could raise comes back to a caller that leaves at once, its result not looked at. So the exit proc added last runs as far as
its first such call, or reads through the nil it got, and `callClosures` goes to none of the others. With `setjmp` all run.

Expected: `nimInErrorMode = false` before `rawQuit(1)` there. In Retro Nim UI (to 0.99.60) an app that ended so kept no state (`keepState`) and
crashed on its way out, a terminal was left as the app had it. `retroui/uirelays/exits` ends the mode before the first of them: every
program with the kit in it has all its exit procs run, its own too.

## 17. An exception raised by a proc called in an `except` branch leaves the one caught behind

```nim
type Bad = object of CatchableError
proc fail(s: string) = raise newException(Bad, s)
proc read(): int =
  try: result = parseInt("x")
  except ValueError as e: fail("not a number: " & e.msg)      # `raise newException(...)` here: right
for i in 1 .. 100_000:
  try: discard read()
  except Bad: discard
echo getCurrentException() == nil                             # false, and 11 MB are held
```

The branch is left by the error that came back from `fail`, past the `popCurrentException` at its end: the `ValueError` stays the thread's
current exception, and the next one caught hangs on it (`up`). A file refused, an answer that is no JSON: a hundred bytes each time, never given
back. At the end of the program the chain is freed one inside the other, and a long one overflows the stack.

Expected: the branch's exception popped on its way out by an error too, as after a `raise` in it. In Retro Nim UI `letGoOfCaught`
(`retroui/uirelays/exits`) takes the chain apart one after another: after each job of its threads, each frame of an `app`, and at the end. The
nightly's fuzzers found it in 0.99.62, where the end began to free it.

---

The first two were found while running Retro Nim UI's tests under
AddressSanitizer (`nimble test` with `-fsanitize=address`, BUILDING.md).
