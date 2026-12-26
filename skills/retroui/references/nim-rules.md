# Nim rules for the kit and for apps: Nim 2 today, Nim 3 tomorrow

(Retro Nim UI 0.99.51 -- a reference of the `retroui` skill: SKILL.md says when to read it.)

How code is written so it copies nothing it need not, allocates nothing in a frame at rest,
makes no cycles, and is ready for Nim 3 (Nimony). For apps and for the kit itself.

## Nim 2 (the default build)

**Arguments.** What a proc only reads it takes as `openArray[T]` (text as `string` or
`openArray[char]`); what it keeps it takes as `sink T`; what it hands back from its own storage
it returns as `lent T`, straight from the field. Inside the kit, where the callers are ours, a
concrete `seq[T]` is fine. `move(x)` only where the compiler cannot move by itself -- a field of a
`var` parameter, `a[i]` in a loop -- never round a `sink` argument; `ensureMove` where a copy must
be an error.

**Prove each copy.** `nim c --expandArc:procName app.nim` prints the proc with its hooks: a
`=copy` or `=dup` in a proc of the frame is a copy each frame. Fix the signature first, a move
second. Look inside a proc, not at a module's top level (everything there shows as a copy). The
kit's hot procs -- `beginFrame`, `endFrame`, `button`, `place`, `text`, `fill`, `present` -- show
none; `label` copies only for text on several lines or wrapped.

**Values, not refs.** A control's state, a layout's node, a draw command are plain objects; a
`ref` is for what has an identity or is shared (a job, a picture). No closure and no `ref` made
per control per frame: a helper proc inside a proc becomes a closure -- lift it to the module.
`template` for a block (`withId`, `panel`), `{.inline.}` for one-line accessors, `func` where
nothing else is touched.

**Nothing made in a frame at rest.** Frame stacks keep their room (`setLen(0)`, never `@[]`); a
string built each frame goes into one kept (`buf.setLen(0); buf.add ...`); an id of a kind and a
label is `idOfLabel(kind, label)`, not `idOf(kind & label)`. Count it: `-d:nimAllocStats`, the
profiler's "allocations", `RETRO_STRICT=1`, `tests/test_noalloc.nim` (every scene there makes
none). Types that own memory outside Nim's (a texture, a Vulkan buffer, a Java reference) are
let go by their owner's code; every Java call frees its local references before it returns.

**Cycles.** A type that can reach itself (a callback holding its owner, a job holding the UI) is
broken with an id or an index, or `{.cursor.}` on the back pointer. Proof: the tests under
`--mm:arc` (no cycle collector) lose nothing under Valgrind, and under `--mm:atomicArc` they pass
(the nightly's "memory" job); `-d:nimOrcStats` counts the cyclic objects ORC frees -- none at rest.

**One frame per input, counted.** A key or a click runs a second frame to show what it changed
after the controls showing it were drawn; the frame report counts it ("frames an input"). The
second is left in: apps read `ui.pressed` themselves, and their change would show an input late.

**Jobs.** `job(key = ..., debounce = ...)`, `query(group = ...)` (async.md). The kit's system
calls go through `offFrame`, a thread of their own -- in the order asked, which the four workers
of `job` do not keep.

**Errors and checks.** A crash in a release build: `--lineTrace:on`. The nightly runs every test
under ASan and UBSan, the memory models, and two apps' smoke runs under Valgrind.

## Nim 3 (Nimony): not ported, kept ready

Read Nimony's own notes before any port (docs/nim3.md has where the kit stands). Nim 3 keeps
`--mm:atomicArc` alone and has no cycle collector yet -- clean under it today is the gate. Where
nil is meant, say so in one place (an `Option`, a proc that says "nil: none"), not in every caller.
Every proc that can raise is marked; an error the kit makes is an enum where it can be. `func`
where nothing else is touched. Macros become plugins: the kit has six (`app`, `keep`,
`retroGlue`, `objcSend`, `webBind`, `winapi`) and adds none. No `method`; a case object where
kinds differ. A nightly job, allowed to fail, runs `nimony c` on the kit's pure modules and says
how many pass.

## Nim 2.4's own leaks (the tools find them)

The kit needs Nim 2.4.4 or later (0.99.31). 2.4.4 frees the old `result`
after `return x`, which 2.2 did not.

- `var x: seq[T]` (a string, a picture, an object of them) declared without
  a value, given one in an `if` or filled in a loop, and then given another
  (`x = sorted(x)`, `x = @[]`): Nim (2.4.4 too, in a loop) never frees the first. The same for
  `result`. Give `x` its value where it is declared (`var x: seq[T] =
  @[]`), `result` one at the proc's start; `python3
  path/to/retroui/tools/writecheck.py app.nim src/` finds them.

- Catching only `IOError` round a file the user opened: the kit's readers
  refuse a damaged file with their own error -- `ValueError`, `FontError`,
  a format's own -- all a `CatchableError`. Catch that and show why
  (`except CatchableError as e: status = e.msg`); a Defect from a reader is
  the kit's bug, never the app's to catch. The kit runs every reader under
  libFuzzer; a reader of the app's own can join it
  (`tests/fuzz/targets.nim`'s `fuzzOne`, `sh tests/fuzz/libfuzz.sh`, then
  `-32`). In a reader of your own, check a size a file gives by taking away
  (`n > data.len - at`, never `at + n > data.len`): on the web (WebAssembly,
  32-bit) the sum of two damaged sizes overflows.

- A `ref object` or a tuple made with a field from a call that can raise
  (`Item(name: r.readName())`, `items.add (key, r.readValue())`): what is
  made or moved into it first is never freed when the call raises. Read into
  a `let`, then make the object or the tuple.

- An object of your own with `=copy`: let go of what the destination held
  before taking the source's, or a count or a handle is kept twice. Its
  `=destroy` must take an object of all zeros (what a move leaves) as
  holding nothing.

## Common mistakes

| Mistake | What happens | Fix |
|---|---|---|
| `=copy` in a proc called every frame | a copy a frame: an allocation for a string or a seq | `openArray` / `sink` / `lent`, then `move`; `--expandArc` to see |
| `@[]` or `newSeq` in the frame's path | an allocation each frame | a kept seq and `setLen(0)` |
| A proc that gives a kept value returns it by value | a copy each call: each frame | `proc f(): lent T`, the value kept in a global or a field (0.99.19: `pixelIcon`, `deviceName`) |
| `label(if s.len > 0: s else: "-")` with `s` kept | the `if` makes a new string: a copy a frame | `if s.len > 0: label s else: label "-"` |
| `idOf("kind:" & label)` | a string made each frame | `idOfLabel("kind:", label)` -- the same id |
| A helper proc inside a proc of the frame | a closure made each frame | lift it to the module |
| A callback that holds its owner | a cycle: never freed under ARC, work for ORC | an id or an index; `{.cursor.}` for a back pointer |
| A new macro | a plugin to write for Nim 3 | a template or a proc |
| `for i, x in aSeq` in the frame's path | `x` copied each time (`pairs`) | `for i in 0 ..< aSeq.len` and `aSeq[i]` |
| `f(if c: a else: b)` with strings | the one chosen copied into a temporary | `if c: f(a) else: f(b)` |
| A pointer to a `string` parameter returned | it points at a copy: freed memory read | point at storage you own (a global, an `Lru`'s value) |
| Two pointers into one `Lru` taken one after the other | the second `slot` may move the first | keep both, then look both up |
| A closure written in a proc that runs often, even in a branch taken once | its room made at each call, at the proc's start | a proc of its own at the module's level (`onThreadDestruction(freeIt)`) |
| `hash(x)` of a float in a cache's key | on 32-bit systems (WebAssembly) 10, 20 and 40 hash alike | `hashF(x)` (retroui/gfx) |
| `var a, b {.threadvar.}: seq[int]` (`{.global.}` too) | only `b` is each thread's own: two threads write one `a`, the heap breaks elsewhere | the pragma after each name; `python3 tools/pragmacheck.py app.nim src/` |
| A `{.threadvar.}` buffer on a worker thread | never let go when the thread ends | `onThreadDestruction(freeIt)` once a thread, behind a threadvar flag |
| `result = failure` after `addr result` went to C | Nim takes it for the first write: the old fields leak | `reset(result)` first |

## In five lines

1. Read-only `openArray`, kept `sink`, handed back `lent`; prove copies with `--expandArc`.
2. Nothing made in a frame at rest: kept buffers, `idOfLabel`, counted by `-d:nimAllocStats`.
3. No cycles: ids, indexes, `{.cursor.}`; proven under `--mm:arc` and `--mm:atomicArc`.
4. Nim 3: atomicArc, nil said in one place, raises marked, no new macros, no methods.
5. The tools: `writecheck.py`, `addcheck.py`, ASan, Valgrind; `scalecheck.py app.nim src/` for a
   width scaled twice (`row([dp(80), -1])`, `dialog open, "Find", dp(520)`, `form dp(110)`: write
   the number) or not at all (`button("Clear", w = 60)`: `w = dp(60)`); `--fix` mends them.
