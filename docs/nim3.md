# Nim 3 (Nimony): where the kit stands

Nimony, the compiler that is to be Nim 3, is not released and does not build Nim 2 code as it
is. The kit is not ported to it. What it does is keep the kit ready, so that the port is a known
size when the day comes. What I read for it: Nimony's design principles
(https://nim-lang.org/araq/nimony.html) and the notes of its 0.3 release; Nimony's own
`doc/differences.md` could not be reached from where this was written -- read it before the port.

## What Nimony changes that touches the kit

- One memory model: `--mm:atomicArc`. A cycle collector is not there yet, and objects that can
  reach themselves are marked `.cyclic` (acyclic is the default).
- A `ref` is not nil unless it says so (`nilable ref T`); nil is checked as an `Option` is.
- A proc that can raise says so (`{.raises.}`); an `ErrorCode` enum can be raised besides
  exceptions; no effect lists (tags).
- Macros give way to plugins: compiled, run after the types are checked.
- Generics are checked where they are written, not only where they are used; concepts matter.
- Closure iterators are not there yet.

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
summary says it.

## Rules for new kit code

- Values, not refs: a `ref` only for what has an identity or is shared (a job, a picture).
- No `method`; a case object where kinds differ.
- A type that can reach itself (a callback holding its owner) is broken with an id or an index,
  or `{.cursor.}` for the back pointer.
- What raises says so; a raise on the frame path goes through a small `{.noinline.}` helper.
- No new macro: a template, or a proc.
