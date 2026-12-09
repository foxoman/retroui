# Nim 3 (Nimony): where the kit stands

Nimony, the compiler that is to be Nim 3, is not released and does not build Nim 2 code as it
is. The kit is not ported to it. What it does is keep the kit ready, so that the port is a known
size when the day comes. What I read for it: Nimony's design principles
(https://nim-lang.org/araq/nimony.html), the notes of its 0.3 release and (0.99.16) Nimony's own
`doc/differences.md` and README, read from its repository.

## What Nimony changes that touches the kit

- One memory model: `--mm:atomicArc`. A cycle collector is not there yet, and objects that can
  reach themselves are marked `.cyclic` (acyclic is the default).
- A `ref` is not nil unless it says so (`nilable ref T`); nil is checked as an `Option` is.
- A proc that can raise says so (`{.raises.}`); an `ErrorCode` enum can be raised besides
  exceptions; no effect lists (tags).
- Macros give way to plugins: compiled, run after the types are checked.
- Generics are checked where they are written, not only where they are used; concepts matter.
- Closure iterators are not there yet.

From `doc/differences.md` (0.99.16), what else touches the kit -- most of it can be had back for
a module with a `{.feature.}` statement, `{.feature: "v2".}` all of it at once:

- A proc may not touch a mutable global unless through a `.sync` routine (atomics, locks) or
  `{.cast(assumeSync).}`; `{.feature: "assumeSync".}` gives a module Nim 2's way back. The kit
  keeps its state in module globals (830 `var` sections): that feature, per module, is the port's
  first line.
- `string` has no zero at its end: a `cstring` of it is a copy (139 conversions in the kit, the
  system calls').
- Exceptions: a routine raises `ErrorCode` values (`IOError` is one, with no message) or one `ref`
  type; `raises: [...]` lists are rejected (6 in the kit); no `CatchableError` / `Defect`.
- Case sensitive (`{.feature: "ignoreStyle".}`); a routine's name without `()` is the routine,
  not a call; an unlabeled `break` leaves a loop, never a `block`
  (`{.feature: "anonBlockBreaks".}`).
- Signed overflow wraps (no `OverflowDefect`); a division by zero ends the program; `range`
  checked when compiling, never when running.
- `f(x, x)` with a `var` parameter is rejected (`{.feature: "lenientAliasing".}`).
- `strformat` gives way to `&` on tuples -- the kit uses no `strformat`.
- `async` becomes `passive` procs, on one loop with the threads; `tags` and `gcsafe` are ignored;
  `ref` counts atomically by default.
- Sum types (an object's `case` without its field), generics checked against concepts where they
  are written, explicit `nil ref` (lenient nils), no multi-methods, cyclic imports with
  `{.cyclic.}`, macros compiled each to a program of its own beside the plugins.

Building it (its README, 0.99.16): clone https://github.com/nim-lang/nimony, then build its
`hastur` tool and run it with `build all` -- `hastur` is a folder of its own in Nimony's sources
now, its program `hastur/hastur.nim` (the nightly job's command builds it so); the compiler and its
tools land in Nimony's `bin/`.

## Where the kit is (0.99.15)

| | |
|---|---|
| `--mm:atomicArc` | the gate. `tests/test_v09915`, `test_noalloc`, `test_widgets`, `test_v09914`, `test_framereport` pass under it (the nightly's "memory" job) |
| cycles | none at rest: under `--mm:arc` (no collector) Valgrind finds nothing lost in `test_v09915` and `test_widgets`; built with `-d:nimOrcStats`, ORC's collector frees no object in any of `test_noalloc`'s scenes (the profiler's counter "cyclic objects freed" says so for any app) |
| macros | six: `app` (retroui), `keep` (retroui/keep), `retroGlue` (retroui/glue), `objcSend` (retroui/native, Apple), `webBind` (retroui/webbind), `winapi` (uirelays/drivers/winimport). Each becomes a plugin, or a template where it can |
| methods, inheritance | no `method` anywhere; 8 types `of RootObj` (a query's entries, a few readers) |
| nil | about 4,000 comparisons with nil, 147 `ref object` types: the largest part of a port. New code says where nil is meant in one place -- an `Option`, or a proc that says "nil: none" -- not in every caller |
| raises | 14 procs say what they raise. New code marks it; an error the kit makes itself is an enum where it can be, not an exception object |
| `func` | 9 (of some 15,000 procs): new code writes `func` where nothing else is touched |
| closure iterators | 4 |

A nightly job, allowed to fail (`nimony` in `.github/workflows/nightly.yml`), builds Nimony and
runs `nimony c` on the kit's pure modules -- those that need nothing of the kit and nothing of the
system: `coords`, `pixelutils`, `lru`, `sha2`, `hijri`, `codepages`, `textfold`, `lorem`,
`uistrings`, `flexlayout`, `forcelayout`, `peres`. How many pass is the Nim 3 progress; the job's
summary says it. (0.99.16, Nimony as its repository was on 9 December 2026, built here: 3 of the
12 -- `coords`, `codepages`, `textfold`. The others stop where the differences above say:
`result` and a local array not proven given a value before they are read (`sha2`, `hijri`,
`lorem`), `IOError` an `ErrorCode` (`uistrings`), `raise` outside a routine marked `raises`
(`peres`), a generic's type not known to have a default (`lru`), `newException` and `%*` of
another standard library (`pixelutils`, `flexlayout`, `forcelayout`).)

## Rules for new kit code

- Values, not refs: a `ref` only for what has an identity or is shared (a job, a picture).
- No `method`; a case object where kinds differ.
- A type that can reach itself (a callback holding its owner) is broken with an id or an index,
  or `{.cursor.}` for the back pointer.
- What raises says so; a raise on the frame path goes through a small `{.noinline.}` helper.
- No new macro: a template, or a proc.
