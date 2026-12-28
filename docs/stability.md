# What stays the same: the API before 1.0

Coming from an older 0.99? [Moving to 1.0](moving-to-1.0.md) is the page for that.

Four levels, so you know what you build on.

| Level | What is in it | What I promise |
|---|---|---|
| **Everyday** | [the everyday calls](everyday.md), and what they give and take (`Column`, `Date`, `PageStack`, `Theme`...) | stays as it is: names, parameters, their order, what they do. A new parameter comes last, with a default |
| **Advanced** | the rest of the kit: [the controls guide](controls.md), [the manual](manual/README.md), [the system's features](system.md), every module you are told to import | kept too, and checked at each release; one that has to go is deprecated for a release first, and the CHANGELOG says what to write instead |
| **Experimental** | the modules in the table below | may be renamed or change between two releases; the CHANGELOG says so |
| **The kit's own** | the calls in [api-own.txt](api-own.txt): of the modules the kit is made with (drawing, letters, drivers, the GPU's calls), in no page, no lesson, no example | nothing: one may change or go in any release. [Ask for one you need](https://github.com/foxoman/retroui/issues) and it is written down, and kept |

Nothing changes silently at any level. A program of everyday calls, all of
them, is built and run at each change of the kit
(`tests/test_everyday.nim`); every exported name of the rest is held against
the last release's list ([below](#checked-at-every-release)).

## Experimental

| Modules | Why |
|---|---|
| `player`, `retrokit web --wasi` and `--player` | what a Player app may import grows with the page's |
| Retro Designer's own files | the designer is young; your `.nim` files are yours and stay plain |
| `llm`, `nnet`, `vision`, `modelstore`, `devicemodel`, `meaning` | models change faster than kits |
| `gpucompute`, `vulkan`, `d3d11`, `d3d12`, `metal`, `webgpu`, `gpubackend` | the GPU's own calls: for the kit, and for an app that draws its own way |
| `photo*`, `toolcustom` | Retro Atelier's engine, shared as it settles |

`glue`, `gluemarks` and a Retro package's folders, `dock`, `retrokit run --hot` and `retrokit tiny` moved up in
0.99.55: they are Advanced now, and keep what they have.

What an app draws with the looks' own shapes (`liftedFace`, `elevation`,
`pressShape`, `lumenButton`...) keeps its names; what it looks like follows the
looks.

## How a change reaches you

- **CHANGELOG.md** names every change to a public proc, type or option,
  under the version that makes it, with what to write instead.
- **Deprecated before removed**: a proc of the first two levels that goes is first marked
  `{.deprecated: "use X".}` for at least one release (the compiler
  says so where you call it), then removed.
- **A changed meaning** (same name, different behaviour) is never done to
  either: it gets a new name.
- **Files the kit writes** (settings, thumbnail caches, the database's
  tables of Retro Mail, saved documents) are read by later versions; a
  format that changes carries its version and is converted on reading.

## Checked at every release

`docs/api.txt` lists what the kit exports, a line a name: every module the
docs tell an app to import, each proc, template, macro and iterator with its
parameters and what it gives, each type with its exported fields or an
enum's values, each constant and variable. It is the last release's list.
Before a release, `python3 tools/apicheck.py check` compares what the kit
exports now with it and names what an app that used it would no longer
build with:

- a proc gone, or one that no longer takes what it took -- one of the same
  name must take the same parameters, in their order and of their types,
  and give the same; parameters added after them with a default are fine;
- a type, a constant or a variable gone; a field of an object, or a value
  of an enum, gone.

A name moved to another module an app reaches through `import retroui` is
still there. A name spelled again another way is the same name to Nim (all
but its first letter, without `_`, in any case): kept; and the
check fails when the kit spells one name two ways (`checkBox` beside
`checkbox`). A result now given as kept (`lent T` for `T`) builds as before. What is taken out on purpose (deprecated for a release first,
as above) is named in `docs/api-breaks.txt` with why, and the CHANGELOG
says what to write instead. Then `python3 tools/apicheck.py write` makes
the list again for the next release, and `docs/api-own.txt`, the kit's own calls, with it: a call gets off
that list when a page is written about it.

## Before 1.0

1.0 starts with nothing deprecated. Until then the names of before 0.99.55 -- `toolButton`, `link` and `field` with
`caption =`, `msgBox` with `msg =`, `uiLanguageCode`, `dismissToast`, `system`'s `openApp`, an `under =` to `videoView`
and `glueView` -- build with a warning that says what to write; `retrokit check --fix` writes it. Every name that went is in
`docs/api-breaks.txt` with why. The kit needs Nim 2.4.4 or newer.

## After 1.0

Semantic versioning: 1.x keeps the everyday and the advanced level as 1.0 has
them; what breaks them waits for 2.0. The experimental level says so on its
page until it moves up.
