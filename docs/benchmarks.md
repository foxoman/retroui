# Benchmarks

What an app made with Retro Nim UI costs, measured by `tools/bench.py`
(its scenes are in `tools/bench.nim`). Medians of 3 runs, the scenes
taking turns. Run it on your own machine for your own numbers.

| | |
|---|---|
| Machine | Intel(R) Xeon(R) Processor @ 2.30GHz, 2 cores |
| System | Linux 6.18.44-fc-v1362 |
| Compiler | Nim Compiler Version 2.4.2 [Linux: amd64], `-d:release -d:useMalloc -d:strip` |
| Drawn on | Xvfb (no graphics card: drawn by the processor) |

## At rest

A number and three buttons, 5 seconds after its first frame, nothing happening.

| | |
|---|---|
| The program (stripped) | 5.9 MB |
| Start to the first frame on screen | 42 ms |
| Memory at rest (resident) | 15.6 MB |
| Processor at rest | 0.02% of a core |

## Busy

600 frames, each asked for 16 ms after the last, as a 60 Hz screen would.

| Scene | Processor a frame | Frames a second | Slowest frames (99th percentile) | Most memory | Allocations a frame |
|---|---|---|---|---|---|
| A list: 100,000 rows of three texts, scrolled 8 pixels a frame | 0.48 ms | 62.0 | 16.9 ms | 15.4 MB | 0 |
| A dashboard: 600 cells, each its own color and a number changing every frame | 0.80 ms | 61.9 | 17.0 ms | 15.1 MB | 0 |
| A document: 40 paragraphs (20,000 letters) wrapped to a new width every frame | 0.76 ms | 61.8 | 17.1 ms | 18.2 MB | 0 |
| Type: 24 lines, each in another of 48 sizes and four faces every frame | 1.08 ms | 62.0 | 17.1 ms | 21.2 MB | 0 |
| A phone: a settings page in the Gloss look, a pixel lower every frame | 0.64 ms | 62.0 | 17.1 ms | 15.8 MB | 0 |
| A feed: 5,000 posts with faces, text, photos and videos' stills, scrolled 8 pixels a frame | 0.59 ms | 66.2 | 17.0 ms | 45.4 MB | 0 |
| A gallery: 10,000 photos of 1600 x 1200 in 200-pixel cells, scrolled 8 pixels a frame | 0.38 ms | 62.0 | 16.8 ms | 43.9 MB | 0 |
| Bunnymark: 10,000 sprites moving and bouncing (`retroui/game`'s `drawSprites`) | 6.35 ms | 62.0 | 17.5 ms | 18.9 MB | 0 |
| Springs: 500 values springing to new places every second | 1.12 ms | 61.8 | 17.1 ms | 14.9 MB | 0 |
| A spinner: a window of 300 still controls, a spinner turning beside them | 0.26 ms | 62.9 | 16.6 ms | 15.3 MB | 0 |
| Memo: the same, the still part in a `memo` | 0.10 ms | 63.2 | 16.4 ms | 15.5 MB | 0 |
| A sidebar of 243 pages beside a page of components, scrolled 32 pixels a frame (GPUI Fast's), 0.99.4 | 0.64 ms | 62.6 | 17.1 ms | 16.1 MB | 0 |
| A data table of 5,000 rows and 8 columns, scrolled 32 pixels a frame (GPUI Fast's), 0.99.4 | 0.67 ms | 62.0 | 17.0 ms | 15.2 MB | 0 |
| A list of 5,000 messages, scrolled 32 pixels a frame (GPUI Fast's), 0.99.4 | 0.30 ms | 157.7 | 16.9 ms | 16.3 MB | 0 |
| A watchlist of 60 symbols, a tenth of its quotes changing every frame (GPUI Fast's), 0.99.4 | 0.34 ms | 61.9 | 16.8 ms | 15.9 MB | 0 |
| Lottie: 12 animations of 200 x 200, each on another frame every frame (Canvas 2D) | 2.81 ms | 62.0 | 17.0 ms | 18.7 MB | 0 |
| Turned: 2,000 sprites drawn smooth, half turning, half one and a half times their size | 26.99 ms | 34.4 | 37.9 ms | 15.9 MB | 0 |
| Shapes: 60 cards whose corners and shadows change every frame, arcs growing, hands turning, 0.99.11 | 3.98 ms | 62.0 | 17.0 ms | 14.6 MB | 0 |
| Glass: six panes of the glass material, one growing and shrinking every frame, 0.99.11 | 0.56 ms | 61.9 | 16.8 ms | 25.9 MB | 0 |
| Paths: 12 blobs of 64 points and a chart's area of 100, their shapes changing every frame, 0.99.24 | 1.04 ms | 60.0 | 17.9 ms | 14.0 MB | 0 |

The allocations a frame are 0.99.24's (`tools/bench.py --compare v0.99.23`): the GPUI Fast
scenes' (494, 266, 81, 360), memo's, the feed's and Lottie's had come to 0 since their rows were
measured; the paths row is 0.99.24's, its other numbers from that comparison.

The processor's time is the whole process's (every thread). The frame rate
stops at the 62 frames a second the scenes ask for (one each 16 ms); the
slowest frames are the time between frames as each starts. Bunnymark's
pictures in a 60 Hz frame, at this rate: 26126.

## Scrolling at 144 Hz (0.99.63)

`python3 tools/bench.py --scroll vulkan,gl,cpu --hz 144 --runs 2` on Linux: everything here that
scrolls, its frames asked for 144 times a second. What the drawing thread itself
works in each of 600 frames, milliseconds; a frame has 6.94. The target: 99 in a
hundred done in half of that, none longer than all of it. The best of the runs.

### vulkan, GPU: llvmpipe (LLVM 20.1.2, 256 bits) (Vulkan 1.4)

| Scene | Median | 95 in 100 | 99 in 100 | The longest | Frames a second here | Draw calls | Allocations | |
|---|---|---|---|---|---|---|---|---|
| list | 0.31 | 0.43 | 0.50 | 0.95 | 142 | 3 | 2 | held |
| messages | 0.13 | 0.40 | 0.52 | 0.89 | 327 | 1 | 2 | held |
| sidebar | 0.44 | 0.63 | 0.78 | 1.38 | 138 | 3 | 2 | held |
| table | 0.45 | 0.62 | 0.69 | 1.14 | 132 | 4 | 2 | held |
| phone | 0.28 | 0.38 | 0.50 | 1.04 | 136 | 1 | 2 | held |
| feed | 0.25 | 0.36 | 0.58 | 5.11 | 146 | 3 | 3 | held |
| gallery | 0.11 | 0.16 | 0.21 | 0.32 | 143 | 1 | 2 | held |
| long | 0.73 | 1.09 | 1.27 | 1.66 | 139 | 1 | 2 | held |
| flick | 0.36 | 0.55 | 0.83 | 1.09 | 132 | 5 | 13 | held |

### gl, GPU: llvmpipe (LLVM 20.1.2, 256 bits) (OpenGL)

| Scene | Median | 95 in 100 | 99 in 100 | The longest | Frames a second here | Draw calls | Allocations | |
|---|---|---|---|---|---|---|---|---|
| list | 0.80 | 1.07 | 1.16 | 1.66 | 156 | 3 | 2 | held |
| messages | 0.13 | 1.11 | 1.24 | 1.41 | 380 | 1 | 2 | held |
| sidebar | 1.30 | 1.55 | 1.84 | 2.05 | 164 | 3 | 2 | held |
| table | 1.09 | 1.51 | 1.81 | 1.94 | 149 | 4 | 2 | held |
| phone | 0.66 | 0.88 | 1.03 | 1.30 | 160 | 1 | 2 | held |
| feed | 0.63 | 0.91 | 1.08 | 3.96 | 162 | 3 | 3 | held |
| gallery | 0.30 | 0.38 | 0.46 | 0.59 | 161 | 1 | 2 | held |
| long | 1.25 | 1.65 | 1.84 | 2.09 | 158 | 1 | 2 | held |
| flick | 0.80 | 1.11 | 1.40 | 1.65 | 144 | 5 | 13 | held |

### cpu, CPU

| Scene | Median | 95 in 100 | 99 in 100 | The longest | Frames a second here | Draw calls | Allocations | |
|---|---|---|---|---|---|---|---|---|
| list | 0.64 | 0.76 | 0.85 | 0.90 | 60 | 0 | 2 | held |
| messages | 0.16 | 0.69 | 0.73 | 0.85 | 153 | 0 | 2 | held |
| sidebar | 0.69 | 0.78 | 0.89 | 1.00 | 61 | 0 | 2 | held |
| table | 0.86 | 1.03 | 1.16 | 1.50 | 60 | 0 | 2 | held |
| phone | 0.78 | 0.96 | 1.12 | 1.35 | 60 | 0 | 2 | held |
| feed | 0.84 | 1.26 | 1.56 | 1.93 | 64 | 0 | 3 | held |
| gallery | 0.39 | 0.49 | 0.57 | 0.67 | 60 | 0 | 2 | held |
| long | 1.49 | 1.82 | 2.13 | 2.44 | 60 | 0 | 2 | held |
| flick | 0.96 | 1.60 | 2.01 | 2.35 | 60 | 0 | 14 | held |

## Against GPUI Fast (0.99.4)

GPUI Fast (github.com/longbridge/gpui-fast) is a fork of Zed's GPUI that reuses what did not
change from one frame to the next; its README measures its `gpui_perf` showcase against upstream
GPUI. Its scenes, written the kit's way in `tools/bench.nim` (`sidebar`, `table`, `messages`,
`quotes`, scrolled 32 pixels a frame as its runs scroll; `spinner` is the kit's own), measured on
this machine with `RETRO_BENCH_PROFILE=1`:

| Scene | GPUI | GPUI Fast | The kit, here |
|---|---|---|---|
| A spinner animating | 5.91 ms | 0.73 ms | 0.28 ms (0.16 with the still part in a `memo`) |
| Scrolling the sidebar | 5.95 ms | 0.79 ms | 0.74 ms |
| Scrolling the data table | 3.07 ms | 0.54 ms | 0.84 ms |
| Scrolling the list | 2.66 ms | 0.39 ms | 0.39 ms |
| Streaming quotes into the workspace | 5.06 ms | 1.35 ms | 0.48 ms |

Not the same measure: GPUI's and GPUI Fast's are their README's -- the main thread's processor
time a frame, their machine, the GPU drawing, up to 144 frames a second; the kit's is the whole
process's (every thread), on this 2-core Xeon, the pixels drawn by the processor and copied to
Xvfb, 60 frames a second. Where the kit is behind, the data table, 0.6 ms of its 0.84 is the
X server's copy of the moved rows to the window -- the drawing went from 0.29 to 0.09 ms once the
grid's rows were moved and not drawn again (0.99.4, as a panel's), and with the GPU the move is a
copy where the frame is. The spinner, the sidebar and the quotes cost the kit what they draw: an
immediate-mode frame whose tiles did not change draws nothing (silky's one buffer of quads with
the clip worked out on the CPU, so a clip never ends a draw, is what the GPU renderer has done
since 0.99.2).

## Beside other kits (0.99.8)

The kit's `list` scene -- 100,000 rows of three texts, scrolled 8 pixels a frame, 600 frames --
written with [egui](https://github.com/emilk/egui) (Rust, eframe 0.33 on OpenGL, `ScrollArea::show_rows`),
[iced](https://github.com/iced-rs/iced) (Rust, 0.14: the rows in view laid out, a row at a time --
it has no list that makes only what shows), [Slint](https://slint.dev) (Rust, 1.18: a `ListView`
of a model that makes the rows' texts as they are asked for) and treeform's
[silky](https://github.com/treeform/silky) (Nim, on OpenGL, its rows drawn as they come into
view), measured as the kit's scenes are: the processor's time a frame (all of the process's
threads, OpenGL's or Vulkan's drawing on the processor with them), the most memory. Medians of
three runs, all of them at one sitting on one computer with no graphics card -- OpenGL is
llvmpipe, Vulkan lavapipe, both on the processor --, so these are the kits' work and the
drawing's, not a GPU's speed.

| The list | its time a frame | memory |
|---|---|---|
| retroui, drawn on the processor | 0.61 ms | 15 MB |
| retroui, Vulkan (lavapipe) | 0.69 ms | 143 MB |
| retroui, OpenGL (llvmpipe) | 0.89 ms | 118 MB |
| Slint, its software renderer | 1.42 ms | 23 MB |
| iced, wgpu (on lavapipe) | 2.18 ms | 138 MB |
| silky, OpenGL (llvmpipe) | 2.23 ms | 127 MB |
| Slint, OpenGL (femtovg, llvmpipe) | 3.91 ms | 139 MB |
| egui, OpenGL (llvmpipe) | 4.64 ms | 110 MB |
| iced, tiny-skia (on the processor) | 8.09 ms | 16 MB |

What they do differs, and the numbers say it: egui lays out and draws the whole window every
frame; iced lays out the rows it is given and draws the window again; Slint keeps its items and
draws the window again; silky draws it all every frame but lays out little (its text placed by
the program); retroui moves the rows that were there and draws the strip that came in. egui,
iced and silky ran unpaced -- a frame as soon as the last was done --, retroui and Slint at 60 a
second (Slint asked by a timer each 16 ms; on OpenGL it drew 599 frames of the 600); their time
a frame is their own either way. The memory on the GPU is mostly OpenGL's or Vulkan's own on the
processor. 0.99.7's table, made on a quieter day, had retroui at 0.74 / 0.72 / 1.00 ms, silky at
1.57 and egui at 3.91: compare a column within one table, not across them.

To run them again: `tools/compare/egui-list`, `tools/compare/iced-list` (`ICED_BACKEND=tiny-skia`:
on the processor), `tools/compare/slint-list` (`SLINT_BACKEND=winit-software`: on the processor)
-- `cargo build --release`, then the program under a screen --, `tools/compare/silky-list/silkylist.nim`
(silky and what its `nimby.lock` names on the path, `FONT=` a .ttf); `RETRO_BENCH=list
RETRO_GPU=cpu|1 RETRO_GPU_API=gl|vulkan` the kit's (`tools/bench.nim`). Since 0.99.25 egui's window is
800 x 600 as the kit's bench's (it was 640 x 480 here), its first frame counted from the
program's start, and `tools/benchnative.py` runs it with Dear ImGui (`tools/compare/imgui-list`)
beside the systems' toolkits -- "Beside the systems' own toolkits" below.

## A benchmark of native GUI kits' scenes (0.99.44)

A chart of One's (onestack.dev/docs/benchmarks) measures it against Rust's and Zig's kits --
Iced, GPUI, zgui, Rune -- on zortax/gui-bench's scenes: a dashboard of 30 rows (and of 3,000)
with a chart and a menu, and a list of a million rows. Its scenes, written the kit's way in
`tools/bench.nim` (`gbhover`, `gbchart`, `gbmenu`, `gbscroll`; the dashboard's rows all in a scroll
panel, none left out, each lit under the pointer), driven through X11's XTest by `python3
tools/bench.py --guibench cpu,gl --runs 3`: the pointer onto a row each 100 ms, the chart's switch
clicked 40 times, the View menu opened by a click and closed by Esc 40 times, the wheel turned 60
times a second for 10 s; each input's time from the X server's time of it to its frame given to
the screen (`inputToScreenStats`), the memory (resident) at the end, the processor's share of the
time. Medians of three runs, on this 2-core VM, Xvfb:

| Scene | The kit, the CPU drawing | The kit, OpenGL (llvmpipe) | One's chart: One / Iced / zgui / Rune / GPUI |
|---|---|---|---|
| Row hover, 30-row dashboard | 0.6 ms (95 in 100: 1.7) | 1.8 ms | 15.2 / 16.4 / 21.9 / 36.6 / 70.1 ms |
| Chart toggle, 30-row dashboard | 0.7 ms (1.8) | 2.1 ms | 25.0 / 35.2 / 40.6 / 34.5 / 76.0 ms |
| Menu open, 30-row dashboard | 0.3 ms (1.4) | 0.3 ms | 26.8 / 37.8 / 51.0 / 59.5 / 66.8 ms |
| Chart toggle, 3,000-row dashboard | 1.1 ms (2.4) | 2.5 ms | 32.5 / 38.8 / 69.6 / 48.0 / 158.8 ms |
| Memory at the end, 30-row dashboard | 17 MB | 108 MB (llvmpipe's own) | 46.7 / 163.6 / 309.4 / 97.2 / 112.3 MB |
| 1M-row scroll, the processor | 3.3 % (56.7 frames a second) | 12.4 % (162 a second, unpaced) | 9.7 / 13.4 / 32.4 % / Rune stalls at 0.7 frames a second / 10.8 % |

Not the same measure, and the numbers say how far: One's chart is an Apple M2's, each input to
the glass of a 60 Hz screen through Metal -- the wait for the screen's next refresh, the
compositor and the display's own time are in it, up to a frame and more; the kit's ends where its
frame is given to the X server, on a computer with no screen. What the kit does with an input --
its frame laid out and drawn -- takes under 1.5 ms in every dashboard scene; the rest of an
input's way to a person's eye is the screen's, the same for every kit on it. While the list
scrolls, the processor draws a frame each refresh (60 a second on the CPU, the wheel's input
waiting up to a frame for it: 13.7 ms); on llvmpipe with no screen to wait for, the frames came
as fast as the inputs and the glides asked (162 a second) -- a GPU with a screen waits for it.
The memory: the kit's whole process on the CPU; on OpenGL most of it is llvmpipe's.

## On the GPU (0.99.5)

`python3 tools/bench.py --gpu vulkan,gl --runs 3` on Linux: medians of 3 runs; the time between
frames (60 a second asked for), the processor's time a frame (every thread), what the GPU
was given a frame (draw calls, vertices, pixels of glyphs and pictures sent), the most
memory (the process's resident memory: a graphics card's own is not in it).

### vulkan

Drawn by: GPU: llvmpipe (LLVM 20.1.2, 256 bits) (Vulkan 1.4). Start to the first frame: 135 ms.

| Scene | Median frame | 99th percentile | Processor a frame | Draw calls | Vertices | Pixels sent | Most memory |
|---|---|---|---|---|---|---|---|
| list | 16.8 ms | 18.3 ms | 0.66 ms | 2 | 1221 | 0 | 125.3 MB |
| dashboard | 16.9 ms | 19.5 ms | 0.91 ms | 1 | 9336 | 0 | 123.7 MB |
| document | 16.7 ms | 18.2 ms | 1.11 ms | 1 | 8424 | 0 | 129.5 MB |
| type | 16.9 ms | 18.3 ms | 1.03 ms | 1 | 3399 | 872 | 133.9 MB |
| phone | 16.8 ms | 18.0 ms | 0.67 ms | 1 | 2748 | 0 | 125.7 MB |
| feed | 16.8 ms | 18.8 ms | 0.71 ms | 3 | 722 | 7 | 191.7 MB |
| gallery | 16.8 ms | 18.1 ms | 0.41 ms | 11 | 44 | 0 | 206.6 MB |
| bunnymark | 66.6 ms | 98.5 ms | 3.11 ms | 1 | 40001 | 0 | 140.5 MB |
| springs | 16.4 ms | 17.8 ms | 1.31 ms | 1 | 983 | 0 | 120.4 MB |
| spinner | 16.4 ms | 17.6 ms | 0.31 ms | 0 | 2 | 0 | 120.7 MB |
| sidebar | 16.8 ms | 18.1 ms | 0.85 ms | 3 | 3667 | 0 | 123.6 MB |
| table | 16.8 ms | 18.8 ms | 0.87 ms | 2 | 2524 | 0 | 126.2 MB |
| lottie | 16.8 ms | 19.1 ms | 3.98 ms | 9 | 200 | 480000 (0.99.24: 0) | 133.6 MB |
| turned | 26.5 ms | 39.0 ms | 1.22 ms | 1 | 12000 | 0 | 125.7 MB |

### gl

Drawn by: GPU: llvmpipe (LLVM 20.1.2, 256 bits) (OpenGL). Start to the first frame: 111 ms.

| Scene | Median frame | 99th percentile | Processor a frame | Draw calls | Vertices | Pixels sent | Most memory |
|---|---|---|---|---|---|---|---|
| list | 16.2 ms | 17.1 ms | 1.08 ms | 2 | 1221 | 0 | 122.8 MB |
| dashboard | 16.2 ms | 17.1 ms | 1.54 ms | 1 | 9336 | 0 | 112.1 MB |
| document | 16.2 ms | 17.1 ms | 1.58 ms | 1 | 8424 | 0 | 116.7 MB |
| type | 16.2 ms | 17.0 ms | 1.39 ms | 1 | 3399 | 872 | 135.6 MB |
| phone | 16.2 ms | 17.1 ms | 0.92 ms | 1 | 2748 | 0 | 115.4 MB |
| feed | 16.1 ms | 17.2 ms | 1.11 ms | 3 | 722 | 7 | 183.5 MB |
| gallery | 16.2 ms | 17.0 ms | 0.48 ms | 11 | 44 | 0 | 169.3 MB |
| bunnymark | 92.6 ms | 150.9 ms | 5.77 ms | 1 | 40001 | 0 | 122.8 MB |
| springs | 16.2 ms | 17.1 ms | 1.44 ms | 1 | 1017 | 0 | 110.7 MB |
| spinner | 16.4 ms | 16.9 ms | 0.30 ms | 0 | 2 | 0 | 111.6 MB |
| sidebar | 16.1 ms | 17.1 ms | 1.25 ms | 3 | 3667 | 0 | 118.7 MB |
| table | 16.2 ms | 17.1 ms | 1.36 ms | 2 | 2524 | 0 | 120.6 MB |
| lottie | 16.2 ms | 17.1 ms | 4.03 ms | 9 | 200 | 480000 (0.99.24: 0) | 117.5 MB |
| turned | 33.1 ms | 47.8 ms | 1.89 ms | 1 | 12000 | 0 | 113.6 MB |

## A table of 3,000 rows (0.99.53)

The table GPUI measures itself with, made with the kit's controls: an order's number, a round of initials, a name, a status in a pill,
a bar, an amount; 1280 x 800, everything laid out and recorded in each frame, rows out of sight too (`nim c -r -d:release tests/bench_table.nim`; one core of the
machine above, no pixel drawn).

| Rows | 0.99.52 | 0.99.53 |
|---|---|---|
| 30 | 0.045 ms | 0.02 ms |
| 300 | 0.36 ms | 0.09 ms |
| 3,000 | 4.2 ms | 0.6 ms |

[BloodUI](https://github.com/Mail-0/BloodUI), a toolkit in a language of its own with no window and no pixels yet, gives 0.073 and 4.9 ms for 30 and
3,000 rows, and 0.95 and 78 ms for GPUI -- on its author's machine, so not to be set beside these line by line. What reading it gave:
let go of what is out of sight before anything is worked out for it, and hash and measure a text in one go. A list that knows its rows' height
draws only those in sight (`visibleRows`, `grid`), and its length costs nothing.

## On your devices (0.99.5)

The tables above are this machine's: Mesa's Vulkan and OpenGL drawn by the processor (lavapipe,
llvmpipe), on Xvfb -- what they show is what each API is given and how the kit's side costs, not a
graphics card's speed. On a desktop with a graphics card, a Mac, an Android phone or tablet, the
same tables come from `tools/bench.py --gpu` and `tools/benchdevice.py android --gpu` (BUILDING.md,
"Measuring on your devices"); the scenes say what drew them, so a backend passed over shows.

On Windows (0.99.6), `python tools/bench.py --gpu d3d12,d3d11,gl` measures Direct3D 12, 11 and
OpenGL on the same scenes -- bunnymark's 10,000 pictures are the sprites' line, one draw call of
40,001 vertices on each. Here they ran only under Wine (Direct3D turned into Vulkan and OpenGL on
the processor): their pixels checked, not their speed, so no table of them is kept. WebGPU's is
the page's own: `?gpu=1&gpudebug=1` says what draws, the browser's performance panel the rest.

## The Glass look and the terminal

Drawn by the processor at 1600 x 1000 (2 threads), medians of 3 runs of
`tests/bench_glass.nim` -- a window of tabs, groups, cards, fields,
lists, buttons and a grid -- and of a terminal of 195 x 65 cells in 256
colors, bold, underlined and with backgrounds, in 0.73.1 and 0.74.0.

| | 0.73.1 | 0.74.0 |
|---|---|---|
| The 3.1 look, every pixel redrawn | 1.7 ms | 1.8 ms |
| The Glass look, every pixel redrawn | 5.1 ms | 3.3 ms |
| The Glass look (dark), every pixel redrawn | 4.9 ms | 3.3 ms |
| The terminal, every pixel redrawn | 3.8 ms | 2.1 ms |
| The terminal, a line written to it | 3.9 ms | 1.7 ms |
| The terminal, a frame with nothing new (built, not drawn) | 1.1 ms | 0.3 ms |

0.74's Glass look draws more than 0.73's -- faces shaded from top to
foot, every field, group and tab page a rounded card -- and takes less:
its rounded shapes are drawn by spans (`rasterRound`). Drawn as any
shape, as 0.73 drew them, the same window took 13 to 18 ms. The
terminal's rows are drawn by runs (`textCells`), not a cell at a time.

The four looks in 0.75.0, the same window every pixel redrawn, medians of
3 runs on one machine:

| Look | Light | Dark |
|---|---|---|
| 3.1 (Classic) | 1.5 ms | |
| Glass | 2.4 ms | 2.5 ms |
| Matte | 2.3 ms | 2.2 ms |
| Gloss | 2.7 ms | 2.4 ms |

Matte draws flat faces and costs less than Glass; Gloss adds a shine on
every face and its lit bars.

In 0.85.0, with the glass effect of 0.84 (the lens at the edges, the glint,
the content fading under the bars), the same window, medians on one machine
(`nim c -r -d:release -d:useMalloc tests/bench_glass.nim`):

| Look | Every pixel redrawn | The pointer over the buttons | Nothing changed |
|---|---|---|---|
| 3.1 (Classic) | 1.7 ms | 0.25 ms | 0.14 ms |
| Glass | 3.2 ms | 0.27 ms | 0.12 ms |
| Glass, dark | 2.9 ms | 0.27 ms | 0.14 ms |
| Glass, solid (`glassSolid`: less transparency) | 2.7 ms | 0.29 ms | 0.13 ms |
| Matte | 2.5 ms | 0.15 ms | 0.09 ms |
| Gloss | 2.7 ms | 0.21 ms | 0.14 ms |
| Gloss, dark | 3.1 ms | 0.33 ms | 0.19 ms |

The glass (its blur and its lens) costs about half a millisecond when every pixel is drawn, and
nothing when only a button changes: what is under the glass is kept from one
frame to the next.

In 0.86.0 the Glass look's cards, menus, tab bars and grouped tables are panes
of the glass material (`glassMaterial`: its body, its band of light, the
accent's glow, its grain and rim), the same window, medians on one machine:

| Look | Every pixel redrawn | The pointer over the buttons | Nothing changed |
|---|---|---|---|
| 3.1 (Classic) | 1.5 ms | 0.15 ms | 0.11 ms |
| Glass | 3.0 ms | 0.25 ms | 0.12 ms |
| Glass, dark | 2.6 ms | 0.26 ms | 0.12 ms |
| Glass, solid | 2.6 ms | 0.25 ms | 0.12 ms |
| Matte | 2.4 ms | 0.14 ms | 0.09 ms |
| Gloss | 2.7 ms | 0.20 ms | 0.13 ms |
| Gloss, dark | 2.7 ms | 0.18 ms | 0.12 ms |

The material costs no more than the glass of 0.85: its still parts (the band,
the glow, the grain, the rim) are made into a picture once for each size,
corners and accent, about 5 ms for a card of 340 x 340 pixels, and only that
picture is drawn after it (the last 48 kept). A canvas's `drawImage` of a picture one
to one, 990 x 312, takes about 1 ms (11 ms in 0.85, which scaled it as any
picture).

In 0.90.0 the flat Harmony look, and a rounded shape's corners measured only near their
circles (the pixels well inside or outside a corner's circle are known without measuring; the
same pixels as before) -- the same window, medians of 6 runs of 0.89.0 and of 0.90.0 taken in
turn on one machine (`nim c -r -d:release -d:useMalloc tests/bench_glass.nim`):

| Look | Every pixel redrawn | The pointer over the buttons | Nothing changed |
|---|---|---|---|
| 3.1 (Classic) | 1.56 -> 1.58 ms | 0.16 -> 0.18 ms | 0.11 -> 0.11 ms |
| Glass | 2.78 -> 2.60 ms | 0.28 -> 0.26 ms | 0.13 -> 0.13 ms |
| Glass, dark | 2.95 -> 2.59 ms | 0.36 -> 0.26 ms | 0.17 -> 0.13 ms |
| Glass, solid | 2.91 -> 2.44 ms | 0.28 -> 0.26 ms | 0.13 -> 0.13 ms |
| Gloss | 2.55 -> 2.44 ms | 0.22 -> 0.22 ms | 0.14 -> 0.14 ms |
| Gloss, dark | 2.45 -> 2.44 ms | 0.20 -> 0.21 ms | 0.13 -> 0.13 ms |
| Harmony | 1.81 ms | 0.14 ms | 0.09 ms |
| Harmony, dark | 1.83 ms | 0.15 ms | 0.09 ms |

Harmony draws each face once, in one color -- no light, shine, shadow or blur --, so it redraws
the window in about the time the 3.1 look takes, and a change under the pointer, or a frame
with nothing new, quicker than any look.

The glyphs drawn are kept, as their masks, for the next frames: up to 16,384
of them and 8 MB (`glyphCacheBudget`, in bytes). Past the budget, the masks
not drawn for two frames are let go, once a frame, so a page of large type
in many sizes does not hold its memory.

In 0.87.0 a pane of the glass material over one flat color -- a card on a plain page, the glass
of a floating window over nothing -- is not blurred: its body over that color is made once and
only drawn, and the tiles round it are left alone. A frame of a player in a clear 822 x 252
window (a pane of the material, a 192-pixel picture turning on it, drawn by the CPU and sent;
`nim c -r -d:release tests/bench_player.nim`, the mean of 200 frames, runs on one machine):

| | 0.86.0 | 0.87.0 |
|---|---|---|
| A frame, drawn and sent | 2.0 to 2.9 ms | 0.3 to 0.5 ms |

The clear window's frame was drawn whole twice by the CPU, on black and on white, its alpha the
difference: in 0.87.0 it is drawn once, as any frame -- only the tiles that changed, each pixel
keeping its alpha as it is drawn. Without that (the glass not blurred, the turned picture
faster, the window still drawn twice) it took 0.9 to 1.4 ms.

Turned pictures draw only where the picture is on each row, stepped along it, and
`smooth = false` takes the nearest pixel while a picture moves. The window above costs what it
did in 0.86 (its runs on this machine spread by a fifth from one to the next).

In 0.93.0 a surface of the phone looks is drawn with shadows, not a line round it, and a shadow
-- under a menu, a dialog, a sheet, a card, the default button's glow -- is one shape whose edge
fades (`softRoundRect`), drawn only where it shows, where rings of outlines were. Each part alone,
six of them (four rows of buttons or fields in each) at 1600 x 1800, drawn by the CPU, the best of
three runs of 200 frames on one machine:

| Drawn alone | 0.92.0 | 0.93.0 |
|---|---|---|
| Glass: a menu's shadow (`softShadow`) | 1.69 ms | 0.99 ms |
| Gloss: a menu's shadow | 2.78 ms | 1.20 ms |
| Glass: buttons (`glassFace`) | 1.53 ms | 0.84 ms |
| Glass: text boxes (`fieldFace`, capsules now) | 0.61 ms | 0.95 ms |
| Glass: cards (`glassPlate`) | 1.07 ms | 1.53 ms |

The whole window of `tests/bench_glass.nim`, every pixel redrawn, costs what it did (its runs
spread by a tenth): 3.1 look 1.6 ms, Glass 3.3 ms (dark 3.1, solid 2.8), Gloss 2.8 ms (dark 2.7),
Harmony 2.2 ms (dark 2.2). A squircle's corners (a card's, smoothed) take the fast way a circle's
do: only the pixels near the curve are measured.

In 0.94.0 a surface's shadow is in two layers (`elevation`): a thin ring a little under it where it
touches, and one soft layer round it. More layers, wider, cost more than they show: four of them
out to 56 design pixels drew a menu's shadow in 8.1 ms. The same six parts, the best of three runs
on one machine:

| Drawn alone | 0.93.0 | 0.94.0 |
|---|---|---|
| Glass: a menu's shadow (`softShadow`, `elevation`) | 0.93 ms | 1.10 ms |
| Gloss: a menu's shadow | 1.07 ms | 1.14 ms |
| Glass: cards (`glassPlate`) | 1.72 ms | 1.86 ms |
| Gloss: cards | 1.15 ms | 1.40 ms |
| Glass: buttons, text boxes | 1.13 ms, 1.06 ms | 1.14 ms, 1.05 ms |

A whole window of `tests/bench_glass.nim` costs what it did -- its runs spread by a tenth and
more: Glass 3.3 ms in both (the best of four), the 3.1 look 1.4, Gloss 2.8 (dark), Harmony 2.2.

## 0.97 against 0.96.1

The same machine, `python3 tools/bench.py --compare 9ad1279` (0.96.1) and the processor's
instructions counted by Valgrind for the scenes both have:

| | 0.96.1 | 0.97.0 |
|---|---|---|
| The list, the dashboard, the document, type, the phone's page | | the same work a frame (Valgrind: within 0.2% of the instructions); the times within the machine's noise |
| Bunnymark: sprites in a 60 Hz frame on the processor | 11,900 (each a `drawBitmap`) | 22,500 (`drawSprites`: rows mixed eight pixels at a time) |
| A gallery of 10,000 photos of 1600 x 1200 in 200-pixel cells | 0.64 ms a frame (each drawn from the whole photo) | 0.36 ms (drawn from copies at their size) |
| A feed scrolling 8 pixels a frame: pixels drawn a frame | 399,000 | 105,000 (the rest moved) |
| A spinner beside 300 still controls | 0.26 ms, 200 allocations a frame | 0.15 ms, 4 (the still part in a `memo`) |
| A window of controls, a dashboard, a feed, a spinner, 200 sprites: allocations a frame | up to 100 | none (`tests/test_noalloc.nim`) |
| A document wrapped anew every frame: memory at most | 16.8 MB | 17.9 MB (the wrapped texts kept: the 1,024 used last) |


## 0.98 against 0.97

The same machine; the processor's instructions counted by Valgrind (Callgrind) -- the clock of a
busy machine of two cores spreads a run by a fifth -- and each kernel giving its plain loop's
very bytes (`tests/test_simdkit.nim`):

| | 0.97.0 | 0.98.0 |
|---|---|---|
| Lottie: 12 animations of 200 x 200 (the `lottie` scene, a frame of the processor) | 3.85 ms | 3.3 to 3.5 ms |
| One Lottie animation of 400 x 400, a frame | 0.80 ms | 0.59 ms |
| Turned: 2,000 sprites drawn smooth (the `turned` scene, a frame) | 50 ms | 27.5 ms |
| A lossy WebP photo of 2000 x 1500 read | 555 million instructions | 350 million |
| A lossless WebP photo of 2000 x 1500 read | 439 million | 237 million |
| A GIF of 20 frames of 600 x 400 read | 277 million | 234 million |
| 122 of Linux's TrueType fonts opened, three letters of each drawn: the program's memory | 115 MB | 13 MB (and 23 MB of the files' pages, mapped) |
| `retrokit run --watch`: a build after an edit | the whole app (75 s) | 2 to 3 s (Nim's incremental compiler) |

What was measured and left as it was: the raster's coverage (a sum carried pixel to pixel --
done four at a time it would add in another order and differ in the last bit), the software 3D
view (its frames go to setting up small triangles, not to filling them), a video's colors made
YUV (its luma was eight at a time already) and the sound mixer (a hundredth of a core).

## 0.99.2 against 0.99 and 0.99.1

The same machine (two cores, Xvfb), `python3 tools/bench.py --compare 57ce0b9` (0.99.0) and
`--compare 2f819d3` (0.99.1); the processor's time a frame, the medians of five runs:

| | 0.99.0 | 0.99.1 | 0.99.2 |
|---|---|---|---|
| The list | 0.54 ms | 0.85 ms | 0.62 to 0.66 ms |
| The dashboard | 0.79 ms | 1.04 ms | 0.89 to 0.91 ms |
| The document | 0.99 ms | 1.17 ms | 0.97 to 1.03 ms |
| The phone's page | 0.79 ms | 1.03 ms | 0.78 to 0.87 ms |
| The gallery | 0.38 ms | 0.71 ms | 0.45 ms |
| Lottie: 12 animations | 3.37 ms | 3.22 ms | 2.94 to 3.20 ms |

0.99.1 began waiting for X11's refresh (the Present extension) and looked for it every
millisecond -- sixteen wakes a frame. 0.99.2 sleeps until just before the refresh is due, and a
build of it with the wait left out gives 0.99.0's times (the list 0.54 ms against 0.52, the
gallery 0.35 against 0.36, the phone 0.71 against 0.71): the tenth of a millisecond left is what
asking the X server for its refresh costs, the price of frames in step with the screen at 60 a
second. The turned scene's 22 allocations a frame are no frame's: its frames are long, and the
checks made every ten seconds (the system's text size, the memory) fall inside what it measures.

A whole window of `tests/bench_glass.nim` in Glass, counted by Valgrind: 3.526 billion
instructions in 0.99.1, 3.244 billion in 0.99.2 (8 % less) -- a rounded shape's middle rows
worked out once, a squircle frame's corners by their reach -- every pixel the same.

What was measured and left: a build taught by a run of the app (`retrokit fast --pgo`) is 2 to 7
% quicker on these scenes (the document and the 3D view 7 %, Lottie 3 %, the dashboard 2 %, the
list within the noise) -- there for an app to use; the kit's own releases are built for other
systems and stay without it. The GPU renderer makes one draw call a frame (the dashboard: 9,300
vertices, 224 KB; the list 101 KB), so vertex arrays, instancing and uniform buffers would take
nothing off it. Frosted glass is now blurred on the GPU with nothing read back (where it waited
for the GPU on every frame something moved under it) -- with the CPU's own blur, not a Kawase
one, so the two draw the same pixels.

## 0.99.31 against 0.99.30

What changed for the processor's drawing is a reason said (`scrollMoveWhy`) and the background let
go quiet as the app ends: `python3 tools/bench.py --compare v0.99.30 --runs 2 --check` on the
processor, as a guard, passed -- no scene worse, none run again; every scene the same time a frame
within the noise (bunnymark 6.95 ms against 7.20, turned 19.6 against 19.3), none allocating a
frame; the memory at rest 15.7 MB against 16.3; the first frame 73.0 ms against 60.5, the two
ticks the runs have shown each release.

The soak's measure (`tools/scenesoak.py`), the feed on Vulkan for three minutes: its memory moved
between three levels some 7 MB apart, 226, 234 and 241 MB, to the end; its floor alone had
"risen" 7.5 MB a minute, the lowest level seen once in the middle third. Its floor and its ceiling
both: 24 KB a minute.

## 0.99.30 against 0.99.29

Nothing in Linux's drawing changed (the release's code is Direct3D's, Metal's and the web page's):
`python3 tools/bench.py --compare v0.99.29 --runs 2` on the processor, as a guard. Every scene the
same time a frame within the noise, none allocating a frame; the memory at rest 16.3 MB against
16.6; the first frame 88.5 ms against 80.5 -- the two ticks 17 ms apart 0.99.29's runs showed, one
release on each. The memo scene compared now (0.193 ms against 0.191).

## 0.99.30: Vulkan's memory at rest, measured

The bench's rest scene on lavapipe, `RETRO_BENCH_FACTS=1`: 154.6 MB resident on Vulkan, 110.7 on
OpenGL (llvmpipe). The kit's own memory of the device: 5.0 MB in 8 allocations (its textures 3.8
MB, its buffers 1.0). The rest is lavapipe's: its library 20.5 MB against llvmpipe's 11.1, its
unnamed memory 20.1 against 2.8, and its heap 43.3 MB against 26.2 -- some 2 MB of compiled code for
each pipeline (without the four of instancing, `RETRO_INSTANCING=0`: 34.2 MB). A GPU's pipeline is
a few KB; nothing of the kit's to cut.

## 0.99.29 against 0.99.28

Both built with Nim 2.4.4 and run in turn at one sitting on this machine (`python3 tools/bench.py
--compare v0.99.28 --runs 3`, and twice each with `RETRO_GPU=1 RETRO_GPU_API=vulkan` and `gl`);
the first frame and the memory at rest run again in turn, eight to twenty-four times each, half
with one release first and half with the other, the medians:

- The first frame: Vulkan (lavapipe) 91 ms where 0.99.28's came at 90 with this release first,
  102.5 against 96 with it second -- whichever runs second is the slower; the feedback each
  pipeline now gives, off, made no difference (101.5 against 104.5). OpenGL (llvmpipe) 82 to 84
  against 82.5 to 85.5. The processor lands on one of two ticks 17 ms apart, about 71 or 88 ms,
  both releases on each: 87 against 81.5 over twenty-four runs.
- The memory at rest the same: Vulkan 161.6 MB against 161.5, OpenGL 111.1 to 111.5 against
  111.0 to 111.5, the processor 15.0 against 15.2.
- Every scene the same time a frame within the noise on the processor, OpenGL and Vulkan, none
  allocating a frame. What the comparison flagged better -- the gallery's slowest frames on the
  processor (18.1 ms against 28.5), the shapes' on Vulkan, the document and bunnymark on OpenGL --
  is the noise: on the desktop nothing in a frame changed unless a switch asks for it. The memo
  scene was not compared on the processor (the tool's own slip, fixed for the GPU runs: see the
  changelog); on Vulkan 0.475 ms against 0.493, on OpenGL 0.138 against 0.146.

## 0.99.29: Vulkan's memory in blocks, measured

`RETRO_VULKAN_BLOCK_MB` unset, 16, 32 and 64 (`setVulkanBlocks`, 0.99.26: off by default), the
bench drawn by Vulkan (lavapipe) on Xvfb, the medians of three runs, MB:

| Blocks | At rest | The gallery, the most | The feed, the most | The turned scene, the most |
|---|---|---|---|---|
| none (each an allocation) | 159.9 | 192.5 | 238.2 | 286.6 |
| 16 MB | 159.7 | 192.7 | 239.0 | 286.1 |
| 32 MB | 159.6 | 191.9 | 246.0 | 286.6 |
| 64 MB | 159.7 | 192.1 | 246.8 | 291.3 |

The same within the noise, the bigger blocks a little more at the most: lavapipe's memory is the
program's own, no driver's room around each allocation. Left off; a phone's driver -- Mali's,
Adreno's -- is where blocks could tell, not measured there.

## 0.99.28 against 0.99.27

Both built with Nim 2.4.4 and run in turn at one sitting on this machine (`python3 tools/bench.py
--compare v0.99.27 --runs 3`, and twice each with `RETRO_GPU=1 RETRO_GPU_API=vulkan` and `gl`);
the first frame and the memory at rest run again in turn, quiet, eight times, the medians:

- The first frame: OpenGL (llvmpipe) 69 ms where 0.99.27's came at 67, Vulkan (lavapipe) 80
  where 80.5, the processor 72 where 73 -- the same; the memory at rest the same (OpenGL 112.4 MB
  against 112.3, Vulkan 162.9 against 162.9, the processor 15.8 against 16.4).
- Every scene the same time a frame within the noise on the processor, OpenGL and Vulkan, none
  allocating a frame. What the comparison flagged better -- the spinner on the processor (0.256 ms
  against 0.295), the glass on Vulkan (0.569 against 0.655), the gallery on OpenGL (0.348 against
  0.386) -- is the noise: on the desktop nothing in a frame changed unless a switch asks for it.

## 0.99.28: the late start, measured and kept to Android

`RETRO_LATE_START=0` and `1 python3 tools/bench.py --latency cpu,gl,vulkan --runs 2` on Xvfb (the
drag scene: a finger's moves sent by XTest, 120 a second; the medians), each frame's first input
and its newest to the screen:

| Drawn by | First, as before | First, begun late | Newest, as before | Newest, begun late |
|---|---|---|---|---|
| CPU | 0.5 ms | 10.4 ms | 0.5 ms | 2.1 ms |
| OpenGL (llvmpipe) | 5.2 ms | 11.8 ms | 5.2 ms | 8.0 ms |
| Vulkan (lavapipe) | 5.3 ms | 16.0 ms | 5.3 ms | 7.9 ms |

Nothing holds Xvfb's frames to a refresh -- each move made a frame of its own, shown at once --, so
holding the input was only lag: the late start is Android's alone, where frames are always held to
the refresh (the device check's A/B measures it there).

## 0.99.27 against 0.99.26

Both built with Nim 2.4.4 and run in turn at one sitting on this machine (`python3 tools/bench.py
--compare v0.99.26 --runs 3`, and twice each with `RETRO_GPU=1 RETRO_GPU_API=vulkan` and `gl`);
what the comparison flagged run again in turn, quiet, eight times (the first frame, the memory)
or four (a frame's time), the medians:

- The first frame, drawn by the GPU: OpenGL (llvmpipe) 80 ms where 0.99.26's came at 114, Vulkan
  (lavapipe) 83 where it came at 112.5 -- the first frame shown by the processor while the GPU
  starts. Vulkan's memory at rest 130.7 MB against 135.3, OpenGL's 114.8 against 115.4. On the
  processor alone the same: 65.5 ms against 73.5 (the noise), 16.2 MB against 16.4.
- The processor: every scene the same within the noise, none allocating a frame; the gallery
  0.343 ms a frame against 0.418, the paths 0.801 against 0.893, the turned scene's slowest
  frames 34.9 ms against 45.9. Vulkan's type (flagged at 0.932 against 0.808) in turn: 1.05
  against 1.13; OpenGL's Lottie (0.857 against 0.760) in turn: 0.769 against 0.781 -- the same.
- What each control costs a frame at rest (`tools/controlcost.py`, every example of the guide in
  its own window): 2,081 allocations a frame all together, where 0.99.26's made 10,613 -- the
  guide's 21 charts of a table 3,054 to 219 (250 to 145 us), the glyph picker 3,037 to 1 (152 to
  23 us), the font lists 1,052 to 0 (56 to 5 us), the file views 143 to 3, a terminal's Arabic
  row 78 to 0, a code editor 66 to 6, a calendar 44 to 2.
- A live HLS stream (`tools/scenesoak.py --scenes video`, issue 12): with hlsdemux2 ranked under
  the old demuxer, 0.99.26 grew 50 MB a minute on the CPU; this release +1.2 MB a minute over
  four minutes on the CPU and +1.8 on Vulkan, GStreamer's first minutes -- ten minutes on Vulkan
  281 MB after the first and 286 at the end.

## 0.99.26 against 0.99.25

Both built and run in turn at one sitting on this machine (`python3 tools/bench.py --compare
v0.99.25 --runs 3`; Vulkan and OpenGL by the same scenes, each twice, the medians; the first
frame ten times each; lag and the soak in turn too). This release adds what only a device can say
-- the lag to the glass, which part of the memory grows -- and frames paced on Android, none of it
on Xvfb; so here:

- The processor: every scene the same within the noise, and no allocation a frame in any of them
  (the first comparison found one a frame in each: the minute's memory sample, see the
  changelog). Bunnymark read 15% slower in the comparison and was run again in turn, quiet: 7.55 ms
  against 7.43, the medians of four. A window at rest 16.2 MB against 16.1, its first frame 75 ms
  against 77.
- Vulkan (lavapipe) and OpenGL (llvmpipe): every scene the same time a frame within the noise,
  the same memory, no allocation a frame (turned: 0.36, the minute's sample of memory's parts on
  the kit's thread -- the bench counts every thread's).
- Vulkan's first frame (the rest scene, the median of ten): 123.5 ms, where 0.99.25's came at 133.5
  and this release's with its early thread off at 144 -- the device made meanwhile, 48 to 58 ms on
  its thread.
- Lag (`--latency`, in turn, the medians of two runs each): the same -- the processor 0.4 to 0.5
  ms, OpenGL 4.0 to 5.0, Vulkan 4.5 to 5.6, each way. The lead from the system's times is a
  finger's, the pacing Android's: X11's mouse is neither.
- Memory that keeps growing (`tools/scenesoak.py`'s measure, three minutes, Vulkan): the feed's
  floor +12 KB a minute (0.99.25 +24), the messages' +4 (+0) -- both flat; their peaks 238.5 and
  163.1 MB against 237.3 and 164.5.
- Vulkan's memory in blocks, measured and left off: the test's frame had 9 allocations (5.4 MB);
  4 MB blocks made 3 but set aside 9.2 MB, 1 MB blocks 8 and 7.2 MB -- the kit already packs small
  pictures into atlases, and a phone's driver gives all of a block at once.

## 0.99.59 against 0.99.58: what closures copied

Nim copied a proc's list, picture or file into the closure it hands to the cores, at every call (`docs/nim-bugs.md`, 14).
The same pixels and bytes, this machine, two cores, the best of two:

| | 0.99.58 | 0.99.59 |
|---|---|---|
| the sample book laid out and saved: eight pages of justified Arabic (`examples/book.nim`) | 217 s | 3.8 s |
| a raw photo of 24 MP in 366 lossless tiles, decoded | 860 ms | 360 ms |
| most memory for it and a filter over 12 MP | 151 MB | 124 MB |
| a PNG, JPEG, TIFF or GIF written: its bytes in memory | twice | once |
| `examples/hello.nim` on X11, the processor drawing: from its start to its first frame, the middle of 27 | 35 ms | 29 ms |

## 0.99.57 against 0.99.56: what is drawn by the dot

One thread (`RETRO_THREADS=1`), the CPU's drawing, the two built alike and run in turns, the best of seven, microseconds; each line's
pixels the same (`RETRO_BENCH_HASH=1`). `tests/bench.nim` first, then scenes of one thing:

| | 0.99.56 | 0.99.57 |
|---|---|---|
| a page of controls, drawn whole | 266.5 | 232.0 |
| 50,000 files as icons, a frame | 687 | 232 |
| ... under the wheel | 1521 | 573 |
| 3.1's icons at 100 / 200 / 300 % | 1101 / 4948 / 20646 | 266 / 916 / 2280 |
| icons that are off, 100 / 200 / 300 % | 2223 / 10745 / 54430 | 533 / 2154 / 6487 |
| a checker's dots | 768 | 94 |
| dotted frames | 2229 | 228 |
| 300 long slanted lines | 4404 | 592 |
| 450 lines about | 7851 | 903 |
| small pictures with holes | 2584 | 1088 |
| fades, 100 / 200 % | 11113 / 48405 | 3644 / 15854 |

The other lines of `tests/bench.nim` are within 2 to 3 % of what they were, all to the better.

## A limit on the GPU's atlases (0.99.56)

Daftar's heavy notebook, full pages of ink at 3000 x 2000, OpenGL in software; `gpuAtlasMost = (2048, 1024)` against the
4096 and 2048 of an app that says nothing:

| | as it was | with the limit |
|---|---|---|
| the kit's memory on the GPU, turning pages | 86 MB | 62 MB |
| at rest | 29 MB | 29 MB |
| going back to the page just left, that frame's own work | 57 to 67 ms | 160 to 240 ms |
| ink under the pen, the median | 14.5 ms | 15.4 ms |

A full page empties an atlas once or twice as it is drawn.

## 0.99.25 against 0.99.24

Both built and run in turn at one sitting on this machine (`python3 tools/bench.py --compare
v0.99.24 --runs 3`; Vulkan and OpenGL by the same scenes, each twice, the medians). This release
adds what a phone shows -- Vulkan's turned window, lag from the system's time -- so the bench's
scenes come out the same:

- The processor: every scene the same within the noise. Turned, type and Lottie read slower in
  the comparison and were run again in turn, quiet: 23.9 ms against 24.4, 1.28 against 1.23, 3.30
  against 3.24.
- Vulkan (lavapipe): the same time a frame, the same draw calls and pixels sent. The turn, first
  read from a push constant, held 5 MB more in every scene, turned or not; as a constant of the
  pipeline it holds 0.7 to 2 MB more at most (the list 163.5 MB against 162.8).
- OpenGL (llvmpipe): the same. The comparison first showed 9 MB more in every scene: 0.99.24's
  programs were on the disk from an earlier run, 0.99.25's not -- neither writes them in a bench
  run (they are written as the GPU stops, at the deep rest, in the background). With none on the
  disk for either, the list held 122.1 MB against 122.0.
- A release APK's library: built so on Linux (clang, thin LTO), the bench's program 5.44 MB where
  it was 5.94 with its unreached sections left out, 0.3 MB less resident at rest.
- Not made, by their numbers: the first frame's glyphs are 11, made in 0.08 ms (a glyph atlas on
  the disk would save that); the UI's face unpacked ahead on the worker started no sooner on two
  cores (the median of twelve starts 50 ms against 48.5).
- From the apps' reports: Vulkan's first frame with nothing cached 158 ms where it was 202 (9
  pipelines made, not 17; lavapipe, the median of four); a scrolled view's move at 2560 x 1600
  (the messages scene on Vulkan) 0.04 ms where it was 0.34, the frame 0.63 ms of the processor
  where 0.94 (the table 0.14 where 0.21).

### Lag: an input's time to the screen (0.99.25)

`python3 tools/bench.py --latency`: a finger drags the list of 100,000 rows (the bench's `drag`
scene), its moves sent through X11's XTest 120 a second, 480 of them; each input's time to the
screen counted from the X server's time of it (`Event.time`), the medians of three runs:

| Drawn by | Median | 95 in 100 | Longest | A frame's processor time |
|---|---|---|---|---|
| the processor | 0.4 ms | 0.6 ms | 1.6 ms | 0.38 ms |
| OpenGL (llvmpipe) | 4.0 ms | 6.4 ms | 7.3 ms | 0.66 ms |
| Vulkan (lavapipe) | 4.2 ms | 5.9 ms | 7.6 ms | 0.36 ms |

On the GPU almost all of it is the present: llvmpipe's swap (1.9 ms) and the scroll's copy that
waits for its drawing (1.7 ms), lavapipe's present copying the image to the X server (3.7 ms);
the kit's own work a frame is 0.1 ms. Moves sent 480 a second took lavapipe to 6.8 ms (each waits
for the present before it). What a phone's screen adds -- its frames queued, its refresh -- is
not here: the frame report's "input to the screen" line and the device check say it on one.

## 0.99.24 against 0.99.23

Both built and run in turn at one sitting on this machine (`python3 tools/bench.py --compare
v0.99.23 --runs 3`; Vulkan and OpenGL by the same scenes, each run twice, the medians). What changed:

| Scene | | 0.99.23 | 0.99.24 |
|---|---|---|---|
| turned (2,000 sprites, the processor) | a frame | 29.2 ms | 24.5 ms |
| shapes (corners, shadows, arcs, the processor) | a frame | 5.76 ms | 4.77 ms |
| paths, Vulkan and OpenGL (lavapipe, llvmpipe) | pixels sent a frame | 299,591 | 46,737 |
| paths, Vulkan | allocations a frame | 18 | 0 |
| a window at rest, the processor: the kit's own | resident | 13.1 - 13.4 MB | 12.6 - 12.8 MB |
| ... its heap | | 1.4 MB | 0.86 MB (FreeSans not unpacked) |
| every scene, OpenGL (llvmpipe) | most memory | 111 - 206 MB | 5 - 10 MB less each |
| OpenGL's first frame, Mesa's own cache off | | 596 ms | 549 ms |

The OpenGL memory is llvmpipe's: its programs given back as binaries, its GLSL compiler not run.
Every other scene the same within the noise, on the processor, Vulkan and OpenGL; pixels the same
as 0.99.23's (the turned and shapes scenes compared frame by frame; the strips against whole
masks on Vulkan and OpenGL). The first frame came out 10 ms later in that comparison and the same
in five runs of each in turn after it (40 and 41 ms): the sitting's, not the change's. The paths
scene is new in 0.99.24 (`tools/bench.nim`); its 0.99.23 numbers are `RETRO_GPU_STRIPS=0`'s.

## 0.99.23: a rectangle a record

bunnymark (10,000 sprites), `RETRO_INSTANCING=0` against the default, the same build, on this
machine's software drivers:

| | four corners (40 bytes each) | one record (64 bytes) |
|---|---|---|
| bytes sent a frame | 1.6 MB | 0.64 MB |
| Vulkan (lavapipe): the GPU's drawing, processor ms a frame | 1.40 | 1.04 |
| Vulkan: the frame's processor time | 3.7 ms | 3.2 ms |
| OpenGL ES 3 (llvmpipe): the GPU's drawing | 4.6 ms | 4.8 ms (its own vertex work, the same) |

On a GPU of its own the bytes are what changes: 0.96 MB a frame less over its bus. The pixels are
the same (`test_v09923` on Vulkan, `test_canvasgpu` on OpenGL ES 3).

## 0.99.22 against 0.99.21

The same machine, `tools/bench.nim` of each built alike (`-d:nimAllocStats`) and run in turn, each
scene once on the processor and once on OpenGL; what a frame allocated and what the GPU was given:

| | 0.99.21 | 0.99.22 |
|---|---|---|
| Lottie on OpenGL | 240 allocations, 7.9 draw calls, 362,260 pixels sent, 3.1 ms | 0, 1 draw call, no pixels, 0.75 ms |
| The sidebar (either) | 494 allocations | 0 |
| Quotes (either) | 360 allocations | 0 |
| The table (either) | 234 allocations | 0 |
| Messages (either) | 81 allocations | 0 |
| The feed (either) | 13.3 allocations | 0.12 (a new post's words) |
| Turned sprites on OpenGL | 5,000 allocations | 0 |
| Glass on OpenGL | 1.2 allocations | 0 |

Lottie's twelve canvases were made pictures each frame for the one gradient in their animation;
its gradient is an island now, painted once and kept. Vulkan (lavapipe) gives the same numbers.
The processor's times of the other scenes are as they were (a test suite ran beside them: within
its noise). Instancing was measured and left: bunnymark's 10,000 sprites send 1.6 MB of vertices
a frame, and of its 4.1 ms of drawing by the GPU here 3.0 are llvmpipe's own work on them, which
instancing keeps.

## 0.99.21 against 0.99.20

The same machine (two cores, Xvfb, Mesa's llvmpipe for OpenGL), `tools/bench.nim` of each built
alike and run in turn, three runs a scene; the processor's time a frame and what the GPU was given:

| | 0.99.20 | 0.99.21 |
|---|---|---|
| The gallery on OpenGL | 0.27 to 0.30 ms, 10.9 draw calls | 0.23 to 0.24 ms, 1 draw call |
| Lottie on OpenGL | 2.89 to 2.97 ms, 7.5 draw calls, 360,000 pixels sent | 2.85 to 2.99 ms, 7.9 draw calls, 362,260 pixels sent |
| The feed on OpenGL | 0.58 to 0.63 ms, 3.3 draw calls | 0.59 to 0.61 ms, 3.3 draw calls |
| Turned sprites on the processor | 34.5 to 34.7 ms | 26.2 to 26.7 ms |

The gallery's small pictures share a page (one texture bound for them all, 512 x 512), its memory
the same; Lottie's animations change every frame, so each keeps a texture of its own, and its 2D
canvases are made whole while they change widely (compared row by row, they cost 10 % more on the
GPU for 4 % fewer pixels sent). Turned sprites step through their picture in fixed point.
Instancing (one record a rectangle) was left again: the busiest interface scene sends 9,336
vertices a frame.

## Beside the systems' own toolkits

The same list -- 100,000 rows of three texts, scrolled 8 pixels a frame for 600 frames after a
second at rest -- made with each system's own toolkit (`bench/native/`) and measured the same way
by `python3 tools/benchnative.py`: from the program's start to its first frame, the processor's
time a frame while it scrolls (the whole process's, every thread), the memory it held at most.
The Performance workflow runs it on Linux (GTK 4, Qt 6, Flutter), Windows (Win32's ListView) and
macOS (SwiftUI's Table), in its summary. Since 0.99.25 it runs the immediate-mode kits too --
Dear ImGui (`tools/compare/imgui-list`, its table drawn with `ImGuiListClipper`, OpenGL in an X11
window) and egui (`tools/compare/egui-list`, eframe on OpenGL) -- and the kit drawn by OpenGL
beside its own drawing, as those two draw only with a GPU. On the machine above, Linux on Xvfb --
no graphics card, each kit drawing as it does without one (GTK 4's renderer, ImGui's, egui's and
the kit's OpenGL on the processor through Mesa's llvmpipe); 0.99.25, one sitting:

| Kit | Start to the first frame | A frame scrolling (processor) | Memory at most |
|---|---|---|---|
| Retro Nim UI | 78 ms | 0.68 ms | 15.7 MB |
| Retro Nim UI (OpenGL) | 161 ms | 0.93 ms | 120.3 MB |
| Qt 6 (Widgets, QTableView) | 54 ms | 0.82 ms | 35.0 MB |
| GTK 4 (GtkColumnView) | 274 ms | 10.00 ms | 202.5 MB |
| Dear ImGui 1.91.5 (OpenGL) | 74 ms | 9.29 ms | 99.3 MB |
| egui 0.33 (OpenGL) | 81 ms | 6.18 ms | 111.6 MB |

The kit takes the least of the processor a frame of all of them, drawn either way: ImGui and egui
lay out and draw the whole window every frame -- on llvmpipe that is every pixel, on the
processor --, the kit moves the rows that were there and draws the strip that came in. On a GPU of
its own each of them costs the processor far less; on a machine without one (a VM, a remote
desktop, Termux:X11) this is what they cost. Drawn by the processor the kit holds the least
memory; drawn by OpenGL it holds the most of the three that are, and it is slower to its first
frame there -- not looked into yet: what is next to win.
Qt 6 starts sooner. Earlier sittings had the kit at 33 to 68 ms to its first frame on its own
drawing: compare a column within one table. Win32, SwiftUI and Flutter are measured on GitHub's
machines.

The same list on phones and with Windows' newer toolkit (0.99.1): Android Views (a ListView,
`android_views.java`), Jetpack Compose (a LazyColumn, `compose.kt`), UIKit (a UITableView,
`uikit.swift`), WinUI 3 (a ListView, `winui.cs`) and React Native (a FlatList,
`react_native.tsx`) are in `bench/native/`, each measuring itself as the others do and saying how
it is built and read at its top. They need a phone, Xcode or Visual Studio's templates, so they
are built and run by hand, not by the Performance workflow; their figures go here as they are
measured.

## The apps

The kit's own apps, built for release (`-d:release -d:strip -d:lto`,
`--opt:size` for all but Retro Atelier and Retro Mail), measured by
`sh tools/appbench.sh` on the same machine: each started in a home of its
own on Xvfb, left alone, then clicked, typed and scrolled through for 16
seconds by the kit's smoke run (`RETRO_SMOKE`).

0.99.21, five of them drawn by the processor and by the GPU (Mesa's
llvmpipe here: the GPU's memory is the process's own, LLVM's 43 MB with it,
so the GPU columns are no phone's), and what the GPU was given a frame
while the smoke run worked them. The Performance workflow's `apps` job
measures every example so on each push (the run's summary):

| App | Program (stripped) | First frame (CPU / GPU) | Memory at rest (CPU / GPU) | Most memory in use (CPU / GPU) | Processor at rest, 3 s (CPU / GPU) | GPU a frame: draw calls | GPU a frame: pixels sent |
|---|---|---|---|---|---|---|---|
| hello | 4.1 MB | 156 ms / 344 ms | 19.8 MB / 149.1 MB | 19.9 MB / 149.2 MB | 1 ms / 2 ms | 1.2 | 94 |
| gallery | 9.1 MB | 147 ms / 370 ms | 21.2 MB / 135.0 MB | 25.3 MB / 157.7 MB | 0 ms / 0 ms | 1.3 | 46 |
| dial | 4.4 MB | 172 ms / 578 ms | 18.4 MB / 158.0 MB | 22.1 MB / 164.1 MB | 0 ms / 0 ms | 1.6 | 60 |
| retroboard | 7.2 MB | 189 ms / 410 ms | 30.0 MB / 174.0 MB | 30.0 MB / 181.5 MB | 1 ms / 75 ms | 2.0 | 1237 |
| photo | 28.6 MB | 186 ms / 421 ms | 39.6 MB / 189.3 MB | 41.9 MB / 193.8 MB | 1 ms / 1 ms | 1.8 | 1592 |

Retro Board's 75 ms at rest on the GPU is the one frame drawn in those 3
seconds. Measured in 0.81.0, the twelve apps on the processor:

| App | Program (stripped) | First frame | Memory at rest | Most memory in use | Processor at rest (3 s) |
|---|---|---|---|---|---|
| hello | 3.6 MB | 16 ms | 10.0 MB | 10.1 MB | 2 ms |
| gallery | 8.1 MB | 25 ms | 16.3 MB | 17.4 MB | 0 ms |
| filemanager | 7.4 MB | 21 ms | 17.3 MB | 18.3 MB | 0 ms |
| photo | 26.7 MB | 46 ms | 32.7 MB | 34.2 MB | 0 ms |
| retroboard | 6.5 MB | 45 ms | 21.2 MB | 23.7 MB | 1 ms |
| mail | 11.2 MB | 23 ms | 22.2 MB | 22.8 MB | 4 ms |
| navigator | 6.3 MB | 354 ms | 158.5 MB | 179.3 MB | 7 ms |
| retrodns | 4.1 MB | 63 ms | 16.7 MB | 17.3 MB | 3 ms |
| podcast | 4.8 MB | 25 ms | 14.3 MB | 22.6 MB | 0 ms |
| grow | 3.7 MB | 24 ms | 11.9 MB | 15.7 MB | 2 ms |
| taskman | 3.9 MB | 16 ms | 14.1 MB | 17.4 MB | 4 ms |
| sevenguis | 3.8 MB | 24 ms | 12.8 MB | 13.6 MB | 0 ms |

Memory at rest is the resident memory 6 seconds after the start (3 seconds
untouched); most in use, the peak while the smoke run worked it. Measured
in 0.81.0, the apps in Suhar App: its eight files were about 0.8 MB of each
program (gone in 0.95: FreeSans's Arabic, RetroSans's, 0.49 MB of the fonts' 1.4 MB, takes
its place). Retro Navigator's numbers are mostly the system's web engine
(WebKitGTK here), which runs beside the app: without it the app alone is
24 MB at rest. The first frames move by
10 to 70 ms from one run to the next here (hello took 87 ms in its first
run, the machine's first, and 16 ms in the next).

## Persistent collections

What `retroui/persist` costs against copying a `seq`, a `Table` or a
`string` for every version kept (an undo history, the last frame's state to
compare with this one's). `nim c -r -d:release tests/bench_persist.nim` on
the same machine, 0.85.0; memory is the resident memory the kept versions
add.

| | Copying | Persistent |
|---|---|---|
| A map of 100,000 ints, made | `Table`: 11.4 ms | `PMap.put` one at a time: 111 to 130 ms; with a builder: 29 ms |
| Every key read | `Table`: 4.4 ms | `PMap`: 10 to 17 ms |
| 1000 edits, every version kept | `Table` copied each time: 410 ms and 605 MB for the first 100 | `PMap`: 1.5 ms and 0.6 MB for all 1000 |
| What changed between two versions (10 keys apart) | every key compared: 11.2 ms | `diff`: 0.02 ms |
| A vector of 100,000 ints, made | `seq`: 0.35 ms | `PVec.add`: 2.6 ms; with a builder: 0.5 ms |
| Every item read | `seq`: 0.15 ms | `PVec`: 0.6 ms |
| 1000 edits of the vector, every version kept | `seq` copied: 79 ms and 63 MB for the first 100 | `PVec`: 0.6 ms, next to nothing kept |
| A text of 1 MB, 1000 inserts, every version kept | `string` copied: 150 ms and 95 MB for the first 100 | `Rope`: 3 to 4 ms and 512 KB for all 1000 |

So: make a large one with a builder, read it as a `seq` or a `Table` would
be read, a few times slower; keep its versions for next to nothing.

0.85 made the vector's `add` four times faster: the versions share the last
items' block, and one of them adds to it in place while it is the newest
(any other copies it first). Its reads count no references on the way down
(four times faster too, as fast as thetos's), and a map's node keeps its keys
beside their values, one block for both.

Beside [thetos](https://github.com/elcritch/thetos) 0.9.1, a library of the
same structures for Nim (after C++'s immer), the same 100,000 ints:

| | thetos | the kit |
|---|---|---|
| A map made | `TrieMap`, in place: 16 to 18 ms | `PMap` builder: 19 to 24 ms (`put`: 118 ms) |
| Every key read | 7 to 10 ms | 9 to 13 ms |
| 1000 versions kept | 1.3 ms, 772 KB | 1.3 ms, 612 KB |
| The diff of two versions (992 changes) | 0.55 ms | 0.61 ms |
| A vector made | `TrieVec`, in place: 1.3 ms | `PVec` builder: 1.2 ms (`add`: 3.4 ms) |
| Every item read | 0.42 ms | 0.45 ms |

thetos builds a map faster in place, and its nodes' counts are atomic, for
versions shared between threads without locks; the kit's read a vector as
fast, keep their versions in less memory, diff as fast, and are written to
and read from NIF as they are (`keepState`) -- with nothing to add to an
app's dependencies.
