# Working on Retro Nim UI

Rules for anyone changing this repository -- people and AI coding agents
alike. To build an app *with* the kit, read `skills/retroui/SKILL.md`.

## The project

- Retro Nim UI (`retroui`), a Windows 3.1 style immediate-mode UI toolkit
  for Nim, by Sultan Al Isaiee (@foxoman) -- www.foxoman.net --
  sultan@foxoman.net. Repository: https://github.com/foxoman/retroui
- `src/retroui.nim` and `src/retroui/` -- the toolkit;
  `src/retroui/uirelays/` -- the platform layer (a fork of nim-lang's
  uirelays, kept generic: see below); `src/retroapk.nim`, `retroios.nim`,
  `retrokit.nim` -- the command-line tools; `retroweb.nim` (web pages) and
  `retrostore.nim` (store packages, 3D models) are retrokit's commands.
- `examples/` -- the example apps (Gallery, Retro Atelier, Retro Files,
  Retro Mail, Retro Communicator, Retro Board, Retro Task Manager, HR
  Book, Retro Navigator, Retro DNS, Retro Podcast, 7GUIs, Notepad,
  Ledger, Charts...). They are
  built only when asked, one at a time (`nimble photo`, `nimble photoexe`,
  `RETRO_APP=photo nimble exe`...), never by `nimble install`. GitHub's
  Release workflow (`.github/workflows/release.yml`, on a `v...` tag or by
  hand) builds Gallery, Files, Photo, Board, Mail, Navigator, DNS, Podcast,
  Music, Dial and the Player for Linux, Windows, Android and macOS, onto
  the release; CI
  builds Retro Atelier's Windows .exe on every push, with zig and with GCC
  (artifacts RetroAtelier-windows and -gcc). `nimble exe` builds with zig
  0.15's clang where it finds one (`RETRO_ZIG`, the PATH, `pip install
  ziglang==0.15.2`), all of it ThinLTO (full LTO needs over 6 GB; zig 0.16
  and 0.17 fail to link a Windows program with LTO), else with MinGW's GCC
  (`RETRO_WINCC=gcc` forces it). With GCC and LTO Atelier's main module is
  too big for a COFF object ("file too big"; `-Wa,-mbig-obj` breaks GCC's
  LTO plugin): it is compiled without LTO (`localPassC` in
  examples/photo.nim).
- `src/retrodesigner/` -- Retro Designer, the visual designer
  (`retrokit designer app.nim` builds it once per computer and runs it;
  docs/designer.md). It reads and changes the user's own `.nim` file with
  Nim's parser (`compiler/parser`), as edits of the text at the nodes'
  places: a change keeps the user's comments, blank lines and style, and is
  read again before it is kept. `registry.nim` is made by `python3
  tools/gendesigner.py` (never by hand): run it after adding or changing a
  control or an example of the guide. A module whose calls change the app's
  own window or ask the system (`retroui/floating`, `retroui/system`) goes in
  its `STD` table: its examples import it, the designer never calls it. A module of controls that
  `import retroui` does not bring (`retroui/shelves`, `retroui/richedit`) goes in its `EXTRA`
  list, or its examples fail in `tests/test_designer.nim`. It stands on public parts of the kit
  (`windowBox`, `inert`, `showMenu`/`hideMenu`, `ui.measuring`/`notePlaced`,
  `peekId`); keep them generic -- they are for any preview, not the
  designer's alone. It is purely a designer: it never runs or compiles the
  user's app.
- `tests/` -- headless tests on a fake screen driver (`tests/harness.nim`).
  Its `run` goes on while the kit holds events too (`eventsWaiting`): work
  that keeps the window alive reads the queued input into the kit's own
  list, and a test that stopped at an empty queue lost those keys (on a busy
  machine only).
- Jobs (`retroui/jobs`): a worker runs a closure made on the screen's
  thread; the closure goes back to that thread to be let go of, and a
  job's value is moved out, never shared (ORC counts a closure's
  references on one thread only). A loop that makes jobs makes each in a
  proc of its own (closures in a loop share the loop's variables).
- Signals (`retroui/signals`) and values kept across `--watch`'s reloads
  (`retroui/keep`, $RETRO_KEEP_STATE set by `retrokit`'s `watchRun`):
  `keep` costs nothing outside `--watch`, and writes from `endFrameHooks`
  at most four times a second, only what changed.
- No thread for each task: a thread that ends leaves behind what ORC's
  cycle collector began for it (`docs/nim-bugs.md` 6, about 4 KB each).
  Work goes to the kit's lasting workers (`retroui/jobs`), or to one
  thread kept for the program's life (`retroui/admin`).
- A call into the system that may wait -- Android's Java (each call a
  round trip by reflection, 10-46 ms on a tablet; on the UI thread, a turn
  waited for), a process of the system's -- is not made in a frame: it
  goes to `offFrame` (`retroui/offframe`, 0.99.14), as a closure literal,
  in order with the others; what it answers comes later. A file the kit
  keeps for the app is written once a frame at most (`notifyAt`'s, from an
  `endFrameHooks` entry), never at each call.
- The `app` block runs as a proc of its own at a module's top level
  (0.99.14): its names are each frame's own, safe in a closure. A
  module's top-level code is globals -- a loop there shares one variable,
  destroyed at the end of its scope --: tests that hand closures on make
  them in a proc (`test_v09914`'s `ask`).
- On the GPU a shape that changes each frame must send nothing: drawn by a
  shader (`disc`, `discs` apart, rounded rectangles, lines, arcs), or its
  mask keyed by its shape alone (its color and alpha given as drawn). A
  pass's texture is taken from `fxTexture` and given back with
  `fxGiveBack`, not made each frame (`GPU blur textures made` counts them).
- uirelays' X11 and Wayland drivers also wait on the descriptors of
  `addWaitSource` (the tray's D-Bus connection): a kit module that needs
  the loop woken by a socket adds one there, generic, never a driver of
  its own.
- `docs/customizing.md` -- how a control is made to look different (its
  options), how controls are put together, how one is drawn, and how the
  kit itself is changed; `examples/bmi.nim` is its worked example, and
  `tests/test_looks.nim` runs its samples. A new look is an option with a
  default that draws what was drawn before (`accent = false`, `boxed =
  false`, `h = 0`, `style = TextStyle()`, an enum such as `GroupLook`),
  never a second control; a colour a scheme may want its own of is a
  `Theme` field with alpha 0 meaning "made from the others", read through
  a proc (`accentColor()`, `goodColor()`); a control that takes a `style`
  is measured with it (`labelWidth(label, st)`, `lineHeight(st)`).
  Every scheme in `builtinThemes` keeps its text readable -- 4.5 to 1 on
  the window, the fields, the buttons, the highlight and the accent
  (`tests/test_looks.nim` fails otherwise).
- Layout in Retro Atelier is the kit's: `retroui/photobook` (a `Book` of
  page `Doc`s: facing pages, masters, numbers, text from page to page,
  ".rpb", PDF), Text Wrap in `retroui/photo` and `retroui/textengine`
  (`Layer.wrap`, `wrapSide`, `wrapOpts`, `wrapHoles`, `wrapOutline`, `wrapContour`
  -- an object's real outline from its pixels, its edges or a document path --;
  `wrapBoundary`, `wrapHandles` to draw and drag it; `rewrap` while a layer is
  dragged follows its live shift or warp; `TextData.holes` and `wrapLeast`; tab stops
  `ParaStyle.tabs` -- `tabAdv` in `layoutPlain` sets each tab as its line is broken; tables
  `tableLaid` (cells `TableStyle.cells`, rows `rowFmts`, a continued box's `tableRow0` and
  `tableHead` set by `remainder`), Table and Cell Styles in `retroui/photo`; the line breaker's `freeSpans`). The app (`examples/photo/book.nim`)
  only shows them. A page's document is an ordinary `Doc`; the book sees
  changes by `Doc.ver`. Pages not shown are parked: never keep a page's
  `Doc` across a call that parks (`park`, `reflow`, `saveBook`,
  `saveBookPdf`, `autoflow`) unless it is in `keep`. An object across the
  spine is its page's; its part on the facing page is a copy
  (`Layer.fromSpan`) that `syncSpread` and `doc` make again -- never
  edit a copy, change the object. The baseline grid is the book's
  (`BookSetup.baseline`); a text on it carries the grid's step and start
  (`TextData.gridStep`, `gridStart`, set by `alignToGrid`), and
  `setSetup` moves them when the grid changes. Drop caps are the type
  engine's (`ParaStyle.dropLines`): the big letters are drawn apart, the
  same letters stay in the text as wide as nothing (carets and indexes
  as they were). A page's margins and columns may be its own or its
  master's (`marginsOf`, `masterMargins`): take them from there -- by page
  (`marginBox(b, i)`, `columnBoxes`, `snapLines(b, i)`) or by master --,
  never from `BookSetup` (that is the book's default only). A master's
  item made a page's own is that page's layer with `masterUid` (and the
  master's item left off the page: `BookPage.overrides`); go through
  `overrideMasterItem`, `removeLocalOverrides`, `detachFromMaster`, never
  by clearing `fromMaster` yourself. A layer clipped to a frame crosses
  the spine only with its frame, clipped to its copy.
  `tests/test_photobook.nim` and `tests/test_photobookapp.nim`.
- Today's editors' filters and adjustments: `retroui/photomore` (each a
  `FilterFn`; adjustment layers with numbers through `paramAdjust`, which
  `photodevelop.adjustmentFn` asks for any kind it does not know).
  `tests/test_photoextras.nim`.
- The photographers' plug-ins built in (0.90): `retroui/photolooks`,
  `retroui/photorender`; the drawing tools `retroui/vectorplus`; a calendar
  `retroui/calendarmaker`, citations `retroui/citations`, a flipbook
  `retroui/flipbook`; other programs' plug-ins and presets
  `retroui/pshost` (.8bf, Windows), `retroui/peres`, `retroui/gmicbridge`,
  `retroui/otherpresets`. A filter that places something takes an `area`
  and finds it with `areaIn` (a preview's piece shows what the whole
  will). Never make a closure inside a `parallelRows`/`parallelFor` body
  (a nested proc that captures): its environment freed on a worker thread
  corrupts the cycle collector's roots -- the crash comes at exit. A
  module's global that a worker thread reads or writes (a queue, a list of
  what ran) lives on the shared heap for the program's life (`allocShared0`,
  never let go): as a program ends its globals are destroyed while a worker
  may still be in them (`retroui/jobs`, 0.95). Never
  bundle a third party's .8bf, .atn, .asl, .csh or .xmp: the tests make
  their own (`tests/data/plugins/WarmFade.8bf` is the kit's, made with
  MinGW from a PARM of its own). `tests/test_v090.nim`; the .8bf host under
  Wine: `sh tests/pshost/run.sh`.
- Vectors from pictures and type: `retroui/imagetrace` (`traceImage`),
  `retroui/photovector` (`textShapes`, `blendShapes`); templates for new
  drawings and books: `retroui/layouttemplates` (no app code in them --
  each template builds a `Book` or is SVG). A new layer's pixels must
  stay memory the system gives as zeros: clear a layer with `clearSet`,
  never by writing zeros over all of it (a layer a shape or text is
  drawn on at once: `addLayer(fresh = true)`, and its first drawing
  clears nothing -- never for a layer whose pixels something else
  writes first), and keep the composite equal
  with `compositeSpans` on and off (`tests/test_photospeed.nim`).
  `tests/test_imagetrace.nim`, `tests/test_outlines.nim`.
- Tables, a font for each script, charts, maps, live shapes, IDML and
  Check Document are the kit's: `retroui/textengine` (`TableStyle`,
  `tableTheme`, `ScriptFont`, `scriptFontsApplied` -- anything that reads
  runs of one font, as the PSD writer and IDML do, takes the text through
  it; a table's widths are its columns' own, in their order, right to left
  too, and its edges as drawn are `TextLayout.gridCols` and `gridRows` --
  an app finds and drags them with `tableEdgeAt`, `dragColumnEdge` and
  `dragRowEdge`, not its own sums; a right-to-left paragraph's `align` is
  by where its lines start -- `textLeft` is at the right -- and IDML's
  sides are the page's, mirrored both ways (`alignOf`, `paraOf`); point
  text justified is set as in a box as wide as its widest line,
  `justifiedPoint`), `retroui/infographics` (`chartSvg`, `mapSvg`: SVG placed with
  `placeSvg`, so a chart is shapes and type), `retroui/liveshapes`,
  `retroui/idml`, `retroui/preflight`. What an app keeps with a layer
  (a chart's or a live shape's settings, as JSON) goes in `Layer.meta`,
  which undo and the file keep. A dialog that changes the document live
  opens one step when it opens, applies when its settings differ from the
  ones last applied, ends the step on OK, and cancels it on Cancel -- or
  when it is closed any other way (a `pending` flag, checked before the
  dialog is drawn). `tests/test_infographics.nim`, `tests/test_idml.nim`.
  `retroui/diagrams` (`placeDiagram`, `diagramOf`, `newCarousel`,
  `placeSlideFrame`, `slideContent`) builds its shape and type layers
  itself, not through SVG, so its text stays in boxes that wrap; each
  field's script picks its font and direction. A group made in code
  (`groupLayers`) is open, and `insertLayer` puts what comes next inside
  it: close it (`collapsed = true`) before adding layers that belong
  beside it -- else every next group nests in the last and the Properties
  panel measures them all each frame. A .rpd keeps a layer only where it
  has pixels (`box` in its description; whole when it fills most of the
  image); a document of many artboards saves and opens small. Measure
  memory with `-d:useMalloc` (as the programs and the tests are built):
  without it every layer takes the canvas's size. `tests/test_diagrams.nim`.
- Retro Atelier shows a length of type (a size, leading, shift, an
  indent, a paragraph's spacing) in type's unit, points by default, at the
  document's resolution: `typeField` in `examples/photo/units.nim`
  (`typePixels`, `typeShort`, `pointsOf`, `pixelsOf`); the document keeps
  pixels. The next text's style (`typeStyle`) is kept in points and set at
  a document's resolution by `typingStyle`; change it through `applyChar`
  or `keepTypeStyle`, never with a document's pixels. Each `typeField`
  needs its own `id`.
- The Move tool with a selection made moves type, a shape or a Smart
  Object whole (`movesWhole`; `beginMove` lifts it whole, the selection
  stays); only a layer of pixels has its selected pixels lifted. Never
  ask to rasterize a layer for a move.
- Notes, lists, search, merge, frames, the grid and brushes are the
  kit's too: footnotes and endnotes and Auto-Size in `retroui/textengine`
  (`insertNote`, `tidyNotes`, `autoSized`: `drawText` sizes the box, so
  undo keeps it), `retroui/booklists` (table of contents, index),
  `retroui/hyphenate` (Liang's patterns, a word in its `CharStyle.lang`:
  `vendor/hyph-*.tex` keep their notices; the programs build in the
  `.tex.z` beside each -- after changing a `.tex`, pack it again with
  `python3 tools/packlzma.py src/retroui/vendor/hyph-*.tex`, which
  `test_textengine` checks), `retroui/textsearch` (GREP patterns over
  characters; glyphs and saved queries), `retroui/hijri` (the Hijri
  dates of the Text Variables: Umm al-Qura's table, its MIT notice in
  `vendor/LICENSE-hijridate.txt`), `retroui/quran` (a Tanzil text
  file the user downloads or has; never put the Quran's text in the
  repository, a test's data or an app: Tanzil's terms want it copied
  verbatim with its source named -- `test_arabictype` has five ayat as
  they are written, to read), `retroui/geopatterns` (Islamic patterns as one path),
  `retroui/datamerge`, `retroui/perspectivegrid` (`ontoPlane`,
  `pixelsOntoPlane`; the grid is `Doc.perspective`, saved),
  `retroui/pathbrush`. Text in a box keeps to it: what does not fit is
  overset (`TextLayout.overflow`), never drawn below the box. Threaded
  frames: `threadText` and `unthreadText` on a page, `threadPages` and
  `unlinkPages(keepText = false)` across a book's pages, as the layout
  program does it (a box's own words go to the story's end; a broken
  thread empties the boxes after it). IDML writes a thread as one story,
  each frame naming the one before and after it, and reads it back so.
  A painted layer copied keeps its memory sparse: `sparseCopy`, never a
  plain `seq` copy of a big layer. `tests/test_handpass.nim` uses every
  tool through the window's input and undoes it all: a tool that changes
  the picture without an undo step, or a step that does not take back
  what it did, fails it.
- The three programs' ways are the kit's too: new blurs in
  `retroui/photoblurs`, the drawing program's path tools in
  `retroui/pathtools`, live effects (Distort & Transform, Warp, Repeat)
  in `retroui/liveeffects` -- set as `liveEffectsHook` and drawn each
  time the shape is, never baked into its path until Expand Appearance;
  more fills and strokes are `ShapeData.appearance`, brushes and widths
  `StrokeBrush` and `WidthPoint`. A paragraph's format is its own:
  `CharStyle.para` names one of `TextData.paraFmts` (0 the text's
  `para`), the paragraph's first letter says which; change paragraphs
  with `setParaFmt` and `changeParas`, never by setting `para` while the
  text has others, and let `insertText` and `deleteText` keep them even
  (`evenParas`, `tidyParaFmts`: the first paragraph's format is always
  `para`, what lists and drop caps read). The Paragraph Composer is used
  for justified text only (Auto), so text set before keeps its lines.
  Text variables (`<file>`, `<date>`, `<head:Style>`, `<ref:name>`) are
  shown by `effectiveText`, written as they are while typed; a book knows
  each page's destinations and running heads (saved with the page) so a
  cross-reference needs no page opened. Links and bookmarks reach the
  PDF through `PdfOptions.dests` and `pageMap`, filled by the book's
  export. Object Styles set only what their `use` flags say. The hot
  loops of mixing, blurring and resampling are in `retroui/simd`
  (`simdkern.h`, the compilers' vectors): a change there keeps the plain
  loop's result -- `tests/test_simd.nim` checks it both ways
  (`-d:retroNoSimd`) -- and is measured with `-d:useMalloc` before it
  stays. `tests/test_photoparity.nim` drives the new tools, panels and
  dialogs of Retro Atelier through its menus and its window's input.
  A layer's pixels are `L.px` (a proc: it opens a parked layer out
  again) over the field `pxRaw`; a layer made in code sets `pxRaw` in
  its constructor, and nothing else reads the field. The layers under
  the current one are kept mixed in tiles (`compositeBelow`), known
  fresh by those layers' settings and their `ver`: whatever changes a
  layer's pixels raises its `ver` (and calls `markAll`), or the tiles
  show what was. A new
  kernel in `simdkern.h`/`simdmix.h` gives the very pixels of the plain
  loop, with AVX2 (`forceAvx2`) and without -- `test_simd` checks both.
  Masters based on masters: `setBasedOn` refuses a ring, and a master's
  own copy of its parent's layers (`fromMaster` set) is never copied on
  again nor written to IDML as its own.
  The kit's own kernels (`retroui/simdkit`, `simdkit.h`: the UI
  renderer's rows, JPEG, PNG, zlib, the camera and video) keep the plain
  loop's very bytes, on x86 with AVX2 (`kitForceAvx2`) and without, on
  32-bit and on ARM -- `test_simdkit` checks each against its loop; one
  that cannot be sure (JPEG's IDCT past its bounds) hands the work back to
  the loop. Helpers taking or giving 32-byte vectors are macros in
  `simdkit.h` and `simdllm.h`: a function of AVX2 and one without pass
  them two ways, and a build without optimizing calls them (the model's
  rows read the wrong place in the tests' builds) -- `tools/warncheck.sh`
  checks every header. What follows a change in another
  layer -- a Flex Layout's frames, a Global Edit's shapes -- is done in the
  same step through `stepEndHook` (`touch`, `touchLayers` there, never
  `endStep`), so one undo takes both back and an undo is not followed. A
  layer's print and reader settings are `L.attrs` (`LayerAttrs`: saved
  only when set); text that is changed while tracked carries who and when
  in its `CharStyle` (`added`, `deleted`, `memo`, `condition`), and
  `effectiveText` leaves out what is deleted or hidden as it prints.
  `retroui/aiconnect` sends nothing until the user has set a service, and
  Retro Atelier shows the commands before running them; its key is kept
  in `retroui/secrets` (`saveAiSettings`/`loadAiSettings`), never in a
  settings file, and asked for only when it is wanted (`withKey`). Spot inks are named on `ShapePaint.spot`; a name
  `Doc.spotInks` does not hold prints in process inks.
- Open and Save As on a phone: `retroui/systemfiles` behind `fileDialog`
  and `filePicker` (Android: `tools/android/RetroActivity.java`, then
  `sh tools/android/build_dex.sh`; iOS: through the Objective-C runtime).
  Its logic is tested with a made-up system (`tests/test_systemfiles.nim`);
  the two real ones are not run by any test.
- SVG in Retro Atelier: `retroui/svgimport` reads (shapes, text, pictures,
  groups, patterns, filters, masks, blending; `svgPieces`, `placeSvg`),
  `retroui/photosvg` writes (`svgOf`, `svgLosses`, `svgOwn`). What one
  writes the other must read back the same: `tests/test_photosvg.nim`
  opens what was written and compares the layers, the type, the picture
  and the file written again. Its SMIL animation (0.99.34: `parseSvgAnimation`, `svgFrame`;
  `retroui/svganim` in the layout) sets each animated attribute on a copy of the file's tree and
  reads it as a still: a new thing a still reads, an animation draws too.
  How it is drawn is compared with resvg:
  `tests/data/svg/*.svg`, each with a .png of it as resvg draws it; a new
  thing read gets a drawing there (`fx-*.svg`: made with resvg_py, 96
  pixels wide, FreeSans given for the text), and where resvg and the
  specification differ (feMorphology's size, feDisplacementMap, an
  feOffset's own rectangle, `direction: rtl`'s start, `text-transform`)
  the specification is followed and tested by numbers instead. What an
  SVG has no word for is written in `data-retro-*` attributes and read
  back by `placeSvg` alone; JSON from a file is read through `ownJson`
  (its length and depth bounded). Text is set on any thread: a thread
  other than the first has faces of its own (`typeWorker`, FreeSans,
  FreeSerif, FreeMono only) -- nothing of the type engine's tables is
  shared between threads. A picture an SVG names by a file is read only
  under the SVG's own folder.
- **The window's thread never asks a disk anything.** A disk may take
  as long as it likes -- a network drive that is not connected, a cloud
  folder -- and the window, its Exit too, would wait with it. What a
  widget needs of the file system each frame it asks with `later`
  (`retroui/background`: answered with what is known, asked on a thread);
  what the user asked for, with `askNow` (waited for a second and a half
  at most). No `dirExists`, `walkDir`, `getFileInfo`, `diskSpace` or read
  of a file in what is drawn every frame; a cloud file that is not on the
  disk (`FileItem.offline`) is read only when it is opened. On Windows a
  window that stops answering writes where (`retroui/hangwatch`): a
  report of one names the proc to move off the thread.
- Mail's checks (`retroui/mailauth`, `retroui/mailsafety`,
  `retroui/domains`, `retroui/dnsquery`) believe a provider's
  Authentication-Results only from its own servers and only the topmost
  (`providerAuthservs`, or one learned from 50 messages and 80 in a
  hundred); a DKIM signature counts only when its domain is the From
  address's own or its organization's, and one that proves nothing (SHA-1,
  `l=`, a testing key, a key under 1024 bits) is never counted as proof.
  `tests/test_mailauth.nim` holds RFC 8463's example and messages another
  program signed: a change to canonicalization keeps them verifying. The
  names kept for examples (.test, .example, example.com...) are never asked
  of DNS. The Public Suffix List and the confusables are vendored data
  (`THIRD-PARTY-NOTICES.md`): fetched again from publicsuffix.org and
  Unicode's own files, packed with `tools/packlzma.py`. Google Fonts'
  families (`src/retroui/googlefontlist.txt`, `googleFontCatalog`) are made
  by `tools/gengooglefonts.py` from the google-font-metadata package's
  api-response.json (npm pack, in a folder of its own); never by hand.
- An encrypted database (`openDb(path, key = ...)`, `src/retroui/cryptvfs.c`):
  4096-byte pages with 40 kept free for each page's nonce and tag, made so
  when the file is new (`SQLITE_FCNTL_RESERVE_BYTES`); the VFS refuses to
  write a page whose last 40 bytes are not zero or a first page that does
  not say so, rather than lose data. SQLite's temporary data stays in
  memory; a rollback journal and temporary files are encrypted too.
  `tests/test_dbcrypt.nim` kills a writer part way: run it after any change
  there. Retro Mail's store is encrypted by default (its key in
  `retroui/secrets`); `secureStore` runs before anything opens it. The
  key is asked of the keyring on a thread of its own (`keyMain`) while the
  window shows -- a keychain that waits for its password, or one that never
  answers (a home of a test's own on macOS), never holds the first frame;
  `storeKey` asks it once and keeps it. `retroui/secrets`' tools stop
  after two minutes and are not asked again then (the files instead).
  Sending over SMTP never writes the Bcc header (`withoutBcc`).
- Several layers picked (Retro Atelier, `examples/photo/picking.nim`):
  shown as the document's own program shows them (`pickLook`: a photo,
  a drawing -- SVG, AI, EPS --, a page of a book); what a transform of
  them changes is `transformLayersOf` (each picked, a group's layers,
  those linked), carried by `retroui/photowarp`'s `LayerShot` (`shotsOf`,
  `carryShots`, `liveShots`, `putDownShots`): pixels shown live and warped
  once at the end (each only where it has something), shapes and type made
  again as the corners move (turned type set through its corners,
  `TextData.persp`), all in one step. A setting of the Layers panel goes
  to every picked layer (`pickedLayersOf`); a layer's color is
  `Layer.label` (`LayerColors`; PSD's 'lclr').
- Artboards (Retro Atelier, `retroui/photocc`, `examples/photo/artboards.nim`)
  are the drawing program's: the document's own list (`Doc.boards`,
  numbered in their order), never layers or groups -- a group with a page
  (`isArtboard`, from a file of before 0.74) is made one when it is opened
  (`boardsFromGroups`). The artwork on one is what has its middle on it
  (`artboardArt`). An edit that needs more canvas grows it first
  (`growCanvasFor`: the whole image saved in the step, so before
  `touchLayers`), and adds how far everything moved to `Doc.grown`, which
  the app takes to keep each view in place (`keepInView`) and sets back.
  They are undone with the layers (`LayerList`, `DocSnap`), kept in the
  .rpd's document.json ("artboards"), drawn under the image by the view
  (each one's paper; the pasteboard round them) and their edges, names
  and handles over it by the app. As pages: `boardFirst` (their first
  number) and `boardFacing` (spreads: the first alone, a right page) are
  undone with them too and kept ("artboardFirst", "artboardFacing"); type
  on one shows its number for `<#>` in `effectiveText` (by `boardOfText`),
  and the app calls `syncBoardNumbers` every frame -- cheap when nothing
  moved -- to draw again the type whose number changed (`Layer.boardMark`).
  The columns of a text box run in the box's direction (`columnize`'s
  `boxRtl`), never by each line's.
- A Smart Object's box is its corners (`SmartData.quad`), which it is
  drawn again into: whatever moves its pixels moves them too, as a new
  `SmartData` (`movedSmart`), with `touchLayers` first so undo brings them
  back (`shiftLayers`, `endMove`).
- Header files of the kit's C (`simdkern.h`, `simdkit.h`, `simdtext.h`)
  are named by cutting the module's own path (`currentSourcePath()` up to
  its last slash), never with `os./` or `parentDir`: those turn "/" into
  "\" when Windows is the target, and the release builds Windows programs
  on Linux.
- Tashkeel is what a combining mark made (`ShapedGlyph.fromMark`), never
  every mark glyph of the font: a font may build its letters from a
  dotless shape and dot glyphs (Reem Kufi), marks in GDEF too, and those
  dots are the letter's -- the tashkeel's color, raise and hiding leave
  them alone. A new font's shaping is checked against HarfBuzz
  (`otshape-cases.txt.z`, made with uharfbuzz) before its fix is trusted.
  The shaper and the bidi algorithm are the kit's own Nim: HarfBuzz and
  FriBidi are references to test against, never linked; a feature of
  theirs the kit needs is written into `retroui/otshape` or
  `retroui/typeset` (HarfBuzz's tables ported, its notice in
  THIRD-PARTY-NOTICES).
- A loop of the kit that calls the app's own code (a panel's body, a
  window's, a callback) walks a copy of its list and skips what has left
  it: that code may open, close or move what the list holds, and Nim's
  `items` stops the program when a list changes under it (`retroui/dock`'s
  `dockPanels`).
- `UndoStack.record` keeps two whole copies of its value a step, up to 200
  steps: an app records that way only what is small; a list or a table
  that grows with the user's data (Retro Podcast's shows, its played
  episodes) goes through `did` with closures holding what changed.
- A closed image in Retro Atelier lets go of all it was (`forgetDoc`,
  called by `closeDoc`): a variable of the app that holds a `Doc`, a
  `DocWin` or one of its layers -- a dialog's, a cache's, a drag's -- is
  dropped there too, or every image closed stays in memory. Under random
  input the memory log (`RETRO_MEMLOG`) says how many are still alive
  (`docsAlive`; one is the Scratch panel's pad, always there).
- A file that is a device or a pipe is never read (`specialFile`,
  `FileItem.special`): a read of one may never end. A read made while
  drawing (`retroui/textfile`: a text or hex shown a piece at a time)
  stops at an `IOError` and keeps why (`error`): some files give one
  partway -- Linux's own under /sys, a disk failing, a share gone. A size
  or a place a file gives is checked against what is left by taking away
  (`at > size - n`), never by adding (`at + n > size`): a damaged 64-bit
  number near the largest overflows the sum, a Defect and not the reader's
  own error (`retroui/zip`'s zip64, found by `fuzz_store`). What an app
  does that reaches outside itself -- ending a process, following feeds
  without end -- is not done under random input (`smokeOn()`): the soak
  runs for an hour on GitHub with a real network and real processes.
- A reader of what comes from outside -- a file, a download, a server's
  answer -- refuses what it cannot read with an error of its own, one an
  app catches (`ValueError`, `FontError`, `IOError`: a CatchableError),
  never with a Defect: no index past the end, no range or overflow, no size
  that asks for more memory than there is. A size a file gives is checked
  before it is multiplied or allocated (`w > 30000`; each side before the
  product), and against what the file still holds (a 180-byte brush asked
  for 557 MB, 0.91); a count before its loop -- a count of things that may
  take no bytes each (an entropy-coded profile) has a limit of its own, or a
  file of 90 bytes keeps the reader busy for seconds. libFuzzer's slow
  inputs (slow-unit-...) are findings too. In a 32-bit program (and
  WebAssembly) a 32-bit number read with its top bit set is below 0 and two
  sizes added overflow where a 64-bit program's do not: a reader's offsets
  are capped (`u32` a gigabyte at most, in 32 bits) or checked by taking
  away, a number's bits made signed through `uint32(int64(v) and
  0xFFFF_FFFF)` -- `sh tests/fuzz/libfuzz.sh -32` reads what a run kept as a
  32-bit program (it found thirteen such readers in 0.91). Every such reader is a target of `tests/fuzz/targets.nim`
  (`fuzzOne`), run under libFuzzer with AddressSanitizer, UBSan and the
  leak check by `sh tests/fuzz/libfuzz.sh` (every night too, four minutes
  a target); a new reader gets its target and its seeds the same day. The
  seeds are made by the kit's own writers when it runs
  (`tests/fuzz/makeseeds.nim`), never copied from other programs' files.
  What it finds is kept in `tests/data/fuzz`, each file named by its
  target (`psd-1.bin`; small, made from our own seeds), and read again by
  `test_v091`.
- A `ref object` made with a field from a call that can raise --
  `PsdValue(kind: pkLong, i: r.i32)` -- is allocated before the call runs:
  when it raises, the object is lost and never freed; a tuple the same, the
  string already moved into it lost -- `items.add (k, r.valueOf(t))` (found
  by the leak check in the PSD descriptors; `docs/nim-bugs.md` 9). The call
  goes into a `let` first, then the object or the tuple is made from it.
- A type with its own `=copy` lets go of what the destination held before
  it takes the source's, and a copy over itself changes nothing (a
  document's tally counted twice, 0.91); a type that must never be copied
  says so (`proc `=copy`(...) {.error.}`), so the compiler moves it or
  refuses. Its `=destroy` takes an object of all zeros -- what a move
  leaves, what `new` makes -- as holding nothing: a handle kept as its
  number + 1, never a number whose 0 is a real one (a sign-in's slot, 0.91).
- `docs/controls.md` -- every control with pictures, made by `tools/shots.nim`:
  the guide's start and contents, its parts each a page of `docs/guide/` (one
  page of half a megabyte is more than GitHub shows). Both are made whole by
  `tools/shots.nim`; never edit them by hand.
- `examples/site.nim` -- the kit's site, made with the kit: the read-me, the
  guide, the syntax, the guidelines, the tutorials, what is new, as they are
  in the repository (a tree beside the page on a desktop, a tab bar on a
  phone; a page's place in the address on the web: `pageLink`,
  `setPageLink`). `sh tools/site.sh` builds it for GitHub Pages with its pages
  as its files (`--lazy-files`), its own words under it for search engines
  (`docs/pages/site.html`, `site-head.html`), Retro Atelier and the Gallery
  beside it; `tests/web/site.js` tries it in a browser (`tests/web/run.sh`).
  A page added to the docs is in it by itself when the contents link it (the
  guide's from `docs/controls.md`, the lessons' from `tutorials/README.md`);
  another page of the repository goes into its `Pages`.
- `docs/apple-audit.md` -- the kit against Apple's guidelines (0.95): the five lenses --
  accessibility, conventions, craft, interaction, words --, each finding with its numbers, the
  guideline, the fix and its test (`tests/test_apple.nim`); what is kept, what isn't fixed, what
  wasn't tried; the kit on a Mac, an iPhone and an iPad, and what that brings to every system. A
  change to a scheme's colors, the text's sizes or the Mac's menu and keys keeps it true.
- `docs/android-audit.md` -- the kit against Google's Android skills and Android 16 (0.95):
  each finding with what, why, the fix and its test (`tests/test_androidaudit.nim`, read from
  the Java, the glue and `retroapk`), what is left as it is, what works, what wasn't tried on a
  phone; and the table of the system's text size on every system (`tests/test_systemtext.nim`).
  A change to the APK's Java, the manifest, the target API level, Back, the insets, the start's
  extras, a notification's buttons or how a system's text size is read keeps it true.
- `docs/desktop-audit.md` -- the desktop audit (0.94): what was checked of the mouse, the keys,
  the menus, the windows in the app, the focus, the tooltips and the names, how
  (`tests/audit_desktop.nim`: every probe in each of the six looks, PASS or FINDING with the
  look and a repro), each finding with its
  priority, cost, fix and test, what is kept on purpose, and what was not tested. A change to
  how the kit takes the keys or the mouse runs the probes again (`nim c -r
  tests/audit_desktop.nim`: no findings) and keeps the page true.
- `docs/hig.md` -- the Retro UI Interface Guidelines: how an app behaves on
  the desktop (Classic and Windows 95's additions) and on the phone (Gloss),
  and the glass of both; each rule says what the kit does by itself and the
  call the app makes, so a rule names only what the kit really does (a
  claim the kit doesn't keep is a bug in one or the other). Its pictures are
  the controls guide's (`docs/controls/*.png`) and the two apps'
  (`examples/higdesk.nim`, `examples/higphone.nim`; `sh
  tools/exampleshots.sh higdesk higphone`), its code snippets compiled
  before a release. A new behaviour of the kit that the guidelines cover
  goes into them.
- `retroui/device` -- what an app reaches past its window: links
  (`takeLink`), one copy (`singleInstance`, `bringForward`: a watcher
  thread wakes the screen's loop with `interruptWaitEvent`), the screen
  lock, motion, picture in picture, drag and drop with other apps, and
  purchases. Android through `tools/android/RetroDevice.java` (Play Billing
  by reflection only: the app brings the library, the kit has none of
  Google's; the biometric sheet of Android 9 and later through
  `RetroBiometric.java`, built against `tools/android/stubs` -- classes of
  later Androids, never put in the APK), iOS and macOS through the
  Objective-C runtime (`native`: classes made at run time for delegates,
  global blocks for LAContext). On Wayland `bringForward` comes forward with
  the token the launcher gave a second copy (`activateApp`, the driver's
  xdg_activation_v1).
  Every call answers on every system: false, `laUnavailable`, `ssUnavailable`.
- `retroui/persist`, `retroui/nif`, `retroui/appstate` -- persistent
  collections (their counts are not atomic: a version goes to another
  thread as a copy), NIF text, the app's state kept on pause and exit
  (`pauseHooks`, `addExitProc`). `tests/bench_persist.nim`'s numbers are in
  `docs/benchmarks.md`, after "The apps" (`tools/bench.py` keeps what comes
  after it).
  Pictures that change only with the day (the calendar, the agenda, the
  Gantt chart, the About and splash boxes, the file pickers) are not
  committed again unless their control changed.
- Screen readers: `src/retroui/uirelays/access.nim` (the tree, its roles,
  states, requests: generic), `core.nim` builds it while one listens
  (`accessNode`, `accessBegin`/`accessEnd`, `accessPress`, `accessSet`);
  the drivers hand it on: `uirelays/atspi.nim` over `uirelays/dbus.nim`
  (X11), `drivers/winuia.nim` (Windows, included by the WinAPI driver),
  `cocoa_backend.m`, `uikit_backend.m`, `tools/android/RetroAccess.java`.
  A new control adds itself (`accessNode` after its `interact`; parts --
  items, tabs -- with `accessSubId`) and takes a press from `accessPress`.
  (0.99.43) A node's own actions (`AccessNode.actions`, `aaCustom`: `accessActions` after a
  control) and its test id (`testId`) go to every driver -- Android's custom actions and resource
  id, iOS's and macOS's custom actions and identifier, AT-SPI's Action interface and
  AccessibleId, UIA's AutomationId (no custom actions there).
- Control styles (0.99.42, 0.99.43): `ControlStyle` and its `*Style` vars in `widgets.nim` before
  the first control; a control that draws itself asks its kind's style first (`styleOn`,
  `styledFace`, `styledInk`, `styledKnob`, `styledField`, `fillPaint`); `styleAll` sets them all
  from a few colors, `styleNone` clears them -- a new style goes in both and in the guide's entry,
  and (0.99.44) in `eachStyle` and the Web look's `webStyleOf` (its index there is its place in
  `eachStyle`; 0.99.46: the Lumen look's `lumenStyleOf` too).
- The Lumen look (0.99.46), Windows 11's: what it draws in `lumen.nim` (its inks by name,
  `LumenInk`, with WinUI's alphas; every face, line, mark and shadow a proc), its schemes and
  accent in `core.nim` (`LumenLight`, `LumenDark`, `lumenSchemes`, `useLumenAccent`), its sizes in
  `fitMetrics` (`lumenRoomy`), its styles in `lumenStyleOf` (`webStyles` puts them, as the Web
  look's), a branch in each control that is shaped otherwise (`lumenLook()`). A change to one is
  drawn beside WinUI's own first, light and dark.
- The Glass look's measures (0.99.46) are iOS 26 and 27's, taken from its screens: `GlassTextEm`,
  `GlassMargin`, `glassRoomy` in `fitMetrics`, `glassCard`, `liquidFace`, `liquidPlatter`.
- The Web look (0.99.44): its tokens and schemes in `core.nim` (`WebTokens`, `webTokens`,
  `webAccent`, `webScheme`, `useWebTokens`, `useWebAccent`, `webRadius`), its styles in
  `widgets.nim` (`webStyleOf`, `webStyles` in `beginFrameHooks`), its sizes in `fitMetrics`
  (`webRoomy`); a DESIGN.md's tokens read into them in `designmd.nim` (`readDesignMd`,
  `useDesignMd`; awesome-design-md's files are read, none kept here). The parts of web apps are `parts.nim`; the fold's API is in `core.nim`
  (`foldState`, `hingeAngle`, `popupRoom`, `aboveFold`, `foldColumns`, `simulateFold`), Android's side in `RetroFold.java` ("fold.info"
  and the like), iOS's in `uikit_backend.m` (`readFold`, `hingeMoved`), `tests/test_foldables.nim`.
- Maps (0.99.43): the world's shapes in `worlddata.nim` (tools/genworld.py), a country's regions
  in `src/retroui/regions/<alpha-2>.bin` (tools/genregions.py: Natural Earth's admin-1 through
  mapshaper), read by `regionShapes` with `staticRead` -- only what an app names is linked.
  (0.99.44) A country's 1:10m outline in `src/retroui/coast/<alpha-2>.bin` (tools/gencoast.py:
  Natural Earth's admin-0, genregions' file form), read by `landTiles` the same way; the land's
  tiles are made in `tilemap.nim` (`landTile`: the countries cut to the tile -- polygons by
  Sutherland-Hodgman, coasts by Liang-Barsky, never the tile's own sides -- as an `MvtTile`, drawn
  by `renderMvtPixels`) on the tile workers, from data made once on the app's thread.
  `mapview.nim` draws whichever its `MapState.shapes` holds through `cur` (`useShapes`,
  `withShapes`); the public lookups (`countryIndex`...) see the world's.
- The kit's own glue (0.99.9): Java one module needs, in the APK of the apps that import it alone
  -- `src/retroui/android/alarm` (`retroui/notifyat`'s receiver: `RetroAlarm.java`, its
  `classes.dex`, `manifest.txt`), marked by `retroGlue(android = ...)` in the module as a package's
  is. Its dex is made by its own `build-dex.sh` (javac, an android.jar of API 26 or newer, d8 or
  dx) and committed; the package's install list (`installExt` in retroui.nimble) takes .dex,
  .java and .sh files, so an installed kit carries it too; tests/test_glue.nim reads it
  (no class of it in the kit's dex). `src/retroui/android/wallpaper` (0.99.10, `retroui/wallpaper`'s
  reader and its storage permission to Android 12) the same way; the floating window's own calls
  stay in `tools/android/RetroFloat.java` (the kit's dex: `tools/android/build_dex.sh`).
- Discs and rings (0.99.9) are drawn exactly -- each pixel's cover from its distance to the middle
  -- on the CPU (`circleMaskInto`) and by the GPU's shader (`ModeDisc` in main.frag) from the same
  numbers (the radius in sixteenths of a device pixel, the hole's a 255th of it: `circleOf`): a
  change to one is a change to the other, the goldens made again (`RETRO_GOLDEN_WRITE=1`) and the
  GPU's checked against them. `faded` is a mask whose cut keeps `uKeep` of what was drawn
  (cut.frag; the CPU's `ckMaskCut` the same). A squircle's mask (0.99.10) gives the shader its
  radius below 0 (`maskCutDraw`), the CPU `cornerCover(..., squircle)`: the same curve as the
  glass material's and `backdropBlur(squircle)`.
- The GPU's upload budget (`gpuUploadBudget`, 0.99.7 on): a picture held back is owed the next
  frame's room first (`owePictures`), a shape is never held two frames running nor where one was
  made the frame before (`heldThere`) -- tests/test_gpubudget.nim holds each. Vulkan's per-frame
  buffer (`ringAlloc`) starts small and doubles as a frame fills it: nothing big held at rest.
- Shapes by their shaders (0.99.11): `Vtx.shape` (a fifth vertex attribute, in every backend's
  input layout -- gpugl, vkdirect, d3d11backend.c, d3d12backend.c, metalbackend.m, web/retro.js:
  40-byte vertices) carries a rounded rectangle's half sizes and radius (`ModeRound`), a line's
  (`ModeLine`, `lineOf`), an arc's (`ModeArc`, `arcOf`), a picture's in rounded corners
  (`ModeBitmapRound`). The CPU's cover (`bandCover`, `lineCover`, `arcCover`) and main.frag's are
  the same numbers: change both, make the goldens again, and tests/test_v09911.nim compares the
  GPU's pixels with the CPU's. The glass material on the GPU is `fxMaterial` (material.frag, its
  numbers from `materialPane`); a `beginMask` whose corners show one command is cut by the
  shader (`MaskShader`), else copied as before. Rest (`restTrimMs`, `onRest`, `trimDrawingAtRest`,
  `gpuTrimAtRest`, each backend's `trim`) lets go only of what is not on the screen.
- Native parts of systems no test runs on (0.99.11): Windows' WinRT (toasts -- `wintoast.nim` --,
  media sessions -- `othersessions_win.nim` --, Windows Hello in device.nim, ICU in
  timezones.nim) through `wincom` with their interfaces' places checked against Wine's IDL
  (`include/windows.*.idl`) and windows-rs; Apple's notification center (`applenote.nim`), camera,
  path monitor, print sheet, BGTaskScheduler through `native`'s `objcSend`. Each is built with
  `nim check --os:windows|macosx [-d:ios]` and, for Windows, run under Wine (where Wine lacks a
  class the call answers false, nothing stops). The pure parts (a toast's XML, a launchd job, a
  systemd timer, an AppUserModelId's name, ICU's zones against the zone files with Linux's ICU:
  tests/test_v09911.nims sets `retroIcuTest`) are tested. `src/retroui/android/clip`
  (`RetroClip.java`: clipboard pictures) is glue as `android/alarm` is, marked by imaging.nim with
  `glueMarkOf` (glue.nim imports core: imaging can't import it).
- Shapes' edges (0.99.12): main.frag works a shape's cover out from the pixel's own place
  (`floor(vPos) + 0.5`) against the shape's middle carried in `uv` -- never a distance
  interpolated across the quad --, so a shape drawn at another place is the same pixels;
  tests/test_v09912.nim draws them at three heights and compares (test_gpuscroll is exact).
- Vulkan straight to the window (0.99.12, vkframes.nim): target 0 is `gFrame` -- the window's
  image held (`gHeld`, acquired at `vdBeginFrame`, its semaphore waited for by the next commands
  sent: `gAcqWait`) or the frame's own (`gOwn`, a size changing, `RETRO_VULKAN_DIRECT=0`). A
  window's image is `upright`: `vdScissor` turns the viewport over, `vdRows` turns scissors and
  clears, `vdCopyOut` blits (its rows to OpenGL's, B, G, R, A to the texture's), `vdReadBack` reads
  it as it lies, and `vdFx` gives the passes that read `gl_FragCoord` its height at push offset
  124 (`uFlipH`, in the SPIR-V tools/shaders.py makes with RETRO_VULKAN only -- `fragXY()` in
  those shaders). B, G, R, A images have passes and pipelines of their own (`gPassesB`,
  `vdKey(..., bgra)`). `vdBufferAge` is the frames since that image was shown. Run the GPU tests
  with `RETRO_TEST_GPU_API=vulkan RETRO_VULKAN_UPRIGHT=1` too (the frame upright off the screen)
  under the validation layer, and test_vkwindow with `RETRO_VULKAN_DIRECT` 1 and 0.
  (0.99.25) A window's image may be `turn`ed too -- Android's pre-rotation: `preTransform` the
  surface's `currentTransform` (90, 180, 270), the image as the screen lies (a quarter turn: its
  sides swapped), drawn straight only. `texSize` is its size as the renderer draws it, `imageRect`
  the renderer's rectangle in the image's numbers (`vdPlace` clamps and turns scissors and clears;
  the damage rectangles too); the shaders' `TURN` is a pipeline constant (`constant_id = 0`,
  Vulkan's SPIR-V only; `vdPipe(..., turn)` makes a turned target's pipelines of their own): the
  vertex shaders turn `gl_Position`, the passes' `fragXY()` turn back with `uTurnW` (push offset
  120) and `uFlipH` (124). A turn read from a push constant cost lavapipe 5 MB in every scene,
  turned or not: a constant leaves an upright pipeline as it was. A turned image's part is copied
  out by `vdCopyTurned` (copied as it lies, drawn turned back: a copy cannot turn) and read by
  `vdReadTurned`. Off the screen `RETRO_VULKAN_TURN=1|2|3` turns the frame's own image: run the
  GPU tests so too (CI does, under the validation layer).
  (0.99.26) Images and buffers take their memory from `vkTake` -- an allocation of its own, or with
  `RETRO_VULKAN_BLOCK_MB` a piece of a block of their kind and memory type (`VkPiece`: its memory,
  offset, block, and the CPU's view where the block is mapped) -- and give it back with `vkGive`,
  never `vkAllocateMemory`, `vkMapMemory` or `vkFreeMemory` of their own; `vkBlockRangesCheck`
  holds the ranges' arithmetic. Blocks are off by default: the kit packs small pictures into
  atlases, so they saved few allocations and set aside up to a block a kind. The device is made by `vulkanStartEarly`'s thread as the app starts
  (`gpuEarly`, called from `startApp` through `gpuStartEarly`, the guard written first). With
  VK_GOOGLE_display_timing each present carries its number (`gPresentNo`), the past timings are
  read after each present into `gGlass`, and `gpuPresentId` / `gpuGlassNs` hand them to core's
  "input to the glass".
- Vulkan's video on Android (0.99.12): `setVulkanVideo` (gpubackend's `gpuVulkanVideo`) asks
  vulkan.nim for the AHardwareBuffer extension and the YCbCr feature; `GpuBackend.video` (vkdirect's
  `vdVideo`, the C in vkvideo_android.c: the import, the conversion, its pipeline) draws a buffer
  that RetroMedia's `ImageReader` gave (`media.texFrame` in its "hb" mode, the buffer through the
  glue's `uirelays_hardware_buffer` and RetroActivity's `uirelaysObject`). Shaders of Vulkan's
  alone go in src/retroui/shaders/vulkan/ (SPIR-V only, `gpuVulkanShaderList`).
- iOS's picture in picture and drag and drop (0.99.12) are `apple_ios.nim` (device.nim imports it);
  Windows' toast activator is wintoast.nim's (`toastArgs`, `toastClsid`, `serveActivator`); macOS's
  helper bundle for a bare program applenote.nim's (`helperNotify`, `runHelper`: a copy of the
  program whose bundle id starts `retro.notify.` runs as the helper); Wayland's blur the driver's
  (`setBlurBehind`, a window relay).
- Input methods: `TextEditingEvent` (`composing`), `ui.composing`, drawn by
  `editAt`; X11 XIM callbacks, Windows IMM, macOS marked text, GTK 4
  preedit, Android `tools/android/RetroInput.java`.
- The Java of the APKs (`tools/android/*.java`) is compiled into
  `src/retroui/androiddex.nim` by `sh tools/android/build_dex.sh` (javac,
  an android.jar of API 33 or later -- `ANDROID_JAR=` one elsewhere --, dx or dalvik-exchange): run it after changing
  one -- `classesDexOf` there is the SHA-256 of the Java it was made from,
  and `test_apk` fails while it is not the Java's now (0.77.0's Java
  reached no APK) -- and use only calls API 23 has (the APKs start on Android 7; a later
  Android's by reflection, or against `tools/android/stubs`). The APKs are made for Android 16
  (API 36, Google Play's floor): Back never comes as `KEYCODE_BACK` there -- a view the Java puts
  in a window of its own listens with `RetroActivity.onBackOfView`, the activity's own listener
  sends the native side the key --; the start's `RETRO_` extras are taken only by a debuggable
  APK, but for the look's (`lookSetting`); a button that opens the app with an action carries
  `actionKey` (docs/android-audit.md). An
  app's own Java goes in with `retroapk --java:DIR`
  (`examples/retrodns/glue`): its `classes.dex` is committed too, made
  again by `sh examples/retrodns/build.sh dex` after its Java changes
  (javac against glue/stubs, then d8 or dx: no android.jar);
  `sh examples/retrodns/glue/tests/check.sh` tests that Java on the
  computer (a JDK: its block list, failover and reasons, and `SplitTls`
  against a TLS server of its own). Its VPN gets past a network only for
  Retro DNS's own queries (the hello in pieces, or by address with no
  name); it never changes other apps' traffic.
- The web view (`webView`, in `htmlview.nim`): the system's engines are
  `webnative.nim` and the file it includes for each system --
  `webnative_gtk.nim` (WebKitGTK, in a GTK thread of its own, its window
  put inside the X11 driver's), `webnative_win.nim` (WebView2 through COM),
  `webnative_wk.nim` (WKWebView through the Objective-C runtime) -- all
  loaded at run time, never linked. An APK's is `tools/android/RetroWeb.java`
  through `systemCall("web.show")`, `"web.info"`..., the protocol
  `tests/test_htmlview.nim` fakes. A new command goes into every one of
  them (the same `webNative*` proc, a `web.` call in the Java) and into the
  fake. The page's side is `retro.post(text)` and a `retro` event on
  `window`, the same everywhere.
- Vulkan (0.99, `src/retroui/vulkan.nim`): loaded at run time (`dlopen`), its structures written
  out by hand -- check a struct against the Vulkan headers before adding one; a property read from
  `VkPhysicalDeviceProperties` by its offset says where it came from. The shaders are
  `tools/vulkan/*.comp`, compiled into `src/retroui/vulkanspv.nim` by `tools/vulkan/build_spv.sh`
  (glslangValidator); `tests/test_vulkan.nim` fails when a shader changed and its words were not
  made again. lavapipe (Mesa's Vulkan on the CPU) runs the tests where there is no GPU.
  `RETRO_VULKAN_STAGED=1` takes the graphics card's way (a staging buffer) on any device.
- Frames shown by the GPU's APIs (0.99.1, `src/retroui/gpuframes.nim`): gfx's `framePresenter`
  is handed the CPU's frame and its changed rows where the driver would have been (`px` nil: the
  driver shows this one -- the system's own text in it); the window's handle comes from
  `WindowRelays.nativeWindow` (X11, Win32, Cocoa: a driver that has none leaves it nil). Vulkan's
  swapchain is in `vulkan.nim` (`vulkanFrames`, `vulkanFramePresent`), Direct3D 11's in
  `d3d11frames.nim` (COM by its vtable slots: check a slot against d3d11.h before adding one),
  Metal's in `metalframes.m`. `tests/test_gpuframes.nim` reads the window back on Xvfb with
  lavapipe; Direct3D and Metal are only built (the workflows), not run, here.
- The Vulkan backend's plumbing (`src/retroui/vkframes.nim`, included by `vulkan.nim` before
  `vkdirect.nim`; until 0.99.6 it was `vkgl.nim`, which carried OpenGL ES on Vulkan too -- gone):
  images kept in GL's rows (no flip but the blit into the swapchain), the ring, the two slots,
  the swapchain, `upload` (rows tightly packed, the texture's bytes a pixel). What is let go of (an
  image) waits in `gGraveyard` for the next command buffer sent (`gSent + 1`), not the frame's
  number: a read back mid-frame waits for that frame's first half only (0.99.3). A sampler never
  gets the image being drawn into (`standIn`). The render pass, pools and slots are made once
  (`gSlotsMade`); `vgStop` leaves every slot idle, so a start after it waits for nothing
  (`waitSlot` waits as long as the GPU takes, a minute at most: then lost). Run a Vulkan test with
  `VK_INSTANCE_LAYERS=VK_LAYER_KHRONOS_validation` (vulkan-validationlayers) after changing it: it
  must say nothing. `gpuRendererRelays` (gfxgpu) is tried before the driver's `gpuRelays` for
  OpenGL -- `src/retroui/angle.nim`: ANGLE through `eglload.openAngle`, only from files an app
  has beside it -- never shipped, never bundled; `tests/test_angle.nim` has Mesa's EGL stand in
  for it on Linux.
- Direct3D (0.99.6, `d3d12backend.c`, `d3d11backend.c` -- C with COBJMACROS against MinGW's and
  the Windows SDK's headers, never vtable slots by hand; their Nim sides `d3d12.nim`,
  `d3d11.nim`; the HLSL compiled and kept by `d3dshaders.nim`, `D3DCompile` linked as Windows'
  own functions are, `winapi`). A descriptor heap's first place is asked through its table with
  the place given (`cpuStart`, `gpuStart`): MinGW's C macros and the SDK's differ there. Direct3D
  12: one root signature (32 root constants at b0, t0..t2 in a table, s4 s5 fixed, s6 a table of
  two samplers), a resource's state tracked (`moveTo`) and moved before it is used another way,
  what is let go of thrown away with the frame (`throwAway`), a run of descriptors a slot
  (`room` before a draw that needs them). Both read a target's rows as OpenGL keeps them, as
  Vulkan's backend does: copy the math from `vkdirect.nim`, not a new one. Try them here under
  Wine (apt's wine64; `mkdir -p /run/user/0`, `WINEPREFIX=...`, `XDG_RUNTIME_DIR=/run/user/0`,
  Xvfb): `nim c -d:mingw --cpu:amd64 tests/test_golden.nim`, then `RETRO_TEST_GPU_API=d3d12 wine
  test_golden.exe` (vkd3d on lavapipe), `d3d11` (wined3d on llvmpipe); `wineserver -k` between
  runs of a window (tests/test_gpuwindow.nim). Wine's HLSL compiler (vkd3d-shader) takes no
  function of several overloads: write such a helper out in the GLSL. CI runs them on Windows on
  WARP with `RETRO_D3D_DEBUG=1` (the Graphics Tools' debug layers): "D3D12 ERROR"/"D3D11 ERROR"
  fails it.
- WebGPU (0.99.6, retro.js's `RetroWg`, `webgpu.nim` its `rw_wg_*`): the device is asked for in
  `prepareGpu` before the app's NimMain; the canvas's context is made only when needed
  (`ensureCanvas`) -- WebGPU's at its first frame shown, WebGL 2's or a 2D one else --, so never
  ask for a canvas context elsewhere. Every texture is rgba8unorm (a mask's coverage in alpha,
  gray and alpha and 565 made whole as they are sent); uploads and copies go into the frame's
  encoder in order with its draws (never `queue.writeTexture`: it lands before draws recorded
  earlier); textures let go of are destroyed after the frame's submit. What is read back comes
  through an OffscreenCanvas (`transferToImageBitmap`, the colours copied in, then alpha drawn as
  gray): WebGPU's own read back is asynchronous. Check it with `sh tests/web/run.sh` (Google
  Chrome with SwiftShader's Vulkan: `--enable-unsafe-webgpu --enable-features=Vulkan
  --use-vulkan=swiftshader`): tests/web/webgpu.js compares WebGPU's, WebGL 2's and the CPU's
  frames (`retroGrab`: a WebGPU canvas is not in a headless page's screenshot, the backend hands
  its frame over as it shows it); tests/web/webgputest.js runs test_golden in a page
  (`?testgpu=webgpu`). Rebuild `retroweb` after changing retro.js: it carries the file.
- Frosted glass on the GPU (0.99.2): `glassMake`/`glassDraw` in gfxgpu do `shrinkBlur` and
  `cpuBarrier`'s drawing in shaders, summing whole levels and dividing as the CPU's integers
  do -- keep the two in step (`tests/test_backdrop.nim` compares them, within 3 levels). Their
  textures are on unit 3 (0, 1, 2 are the renderer's atlases and bitmaps); a blur made there has
  no `px` (`forgetGpuBlurs` when its texture goes).
- The compositor thread (0.99.1, `gfx.nim`'s `presentAsync`): only for a driver with
  `presentAnyThread` (the framebuffer console); `presentWait` before the frame's pixels are
  drawn on again, and before anything reads them (`pictureOf`, `overlayNow`).
- Views under the app's drawing (0.99, Android): `underView` in `core.nim` makes the spot
  see-through (`hole`, `ckHole` in `gfx.nim` and `gfxgpu.nim`) and hands a press no control
  took to `systemCall("under.touch")`; `tools/android/RetroUnder.java` lays the view in the
  window's content behind the app's SurfaceView, which `RetroActivity.pictureOver` makes again
  see-through and on top of the window (0.99.3: `setZOrderOnTop` -- a media overlay sits behind
  the window and cut a hole in it, which hid every view's own drawing). `RetroMedia` (a Show's
  "u"), `RetroGlue` (a show's "u") and `RetroWeb` (`web.under`) use it; `tests/test_under.nim`
  and the fake in `tests/test_htmlview.nim` check the kit's side. (0.99.3) Over the drawing too:
  every system view is placed there for its whole life (`RetroUnder.place(..., under)`, a
  screen reader kept off it when under) -- never moved into a window of its own and back
  (TalkBack stopped on that; 0.99.31: `RETRO_WINDOW_SURFACE=1`, the old windows, gone); over, the kit cuts its place clear at the end of its layer (`overView`,
  `gfx.holeAtEnd`, `frameFinish`) and does not hide it for menus and dialogs
  (`viewsInPicture()`). `tests/test_overview.nim`; on a device, `tests/android/devicecheck.nim`.
- The frame tree (0.99.3, `core.nim`): `nodeAdd` from `nodeBegin`/`nodeEnd` (rows in
  `beginRowPx`/`endRow`, groups in `beginGroup`/`groupEnd` and widgets' caption groups, panels,
  `barOver`, sheets, dialogs -- every early return of theirs ends its node), `recordHit` (each
  `interact` and `takePressIn` that can take input), `viewNode` (system views). `ui.tree` is the
  last frame's: `frameSetup` finds the press's control in it, layer by layer from the top (the
  `whole` ones after the parts in them; a `takePressIn` part asked before a control it lies in,
  under half its size, before that control: the kit's "before the box's own press" parts). A part
  a container draws over the app's content after it (a window's size grip) is said again with
  `hitOnTop`; a bar drawn over the page on a higher layer asks there with `inputAs = LayerBase`
  (`barOver`, `bottomNav`'s glass capsule). `frameFinish`'s arrow keys walk `treeNow` by
  `stopParent`. `memo` keeps a part's nodes with their parents counted from its first. Keep the
  nodes' begin and end balanced: an unbalanced one only spoils its frame's tree, but the arrows
  and the presses read it.
- Scrolled views moved (0.97 CPU, 0.99.3 GPU): `noteScrolled` (a panel's commands, its
  `viewClip`: clips inside it moved with the content, `contentClip`) and `moveScrolled` in
  `gfx.nim`; on the GPU `gpuPresent` sets `scrollMover` (`gpuMoveRows`: `FxCopy`, fx program 6)
  where the last frame is -- the screen's buffer at age 1, else the kept frame -- and adds what
  moved to the parts shown and remembered. `tests/test_scrollground.nim`,
  `tests/test_gpuscroll.nim`.
- The GPU on systems without an EGL window (0.99.3): `drivers/gpuread.nim` -- EGL with no
  window, a framebuffer of its own bound in `gpuReady`, the changed parts read into the driver's
  buffer in `swapGpuDamage` -- for the Wayland driver (the protocol is the kit's own: no
  libwayland, so no EGL surface), the screen driver and GTK 4 (read into the cairo surface it
  paints, made opaque; `gpuReadReady` makes its context current again, since GTK's own
  renderer makes its one current; `tests/gtk4/run.sh`). Siwin draws through the system's
  driver it borrows (X11: EGL on Siwin's window); FigDraw's drivers through FigDraw. macOS: `cocoa_gl*` in
  `cocoa_backend.m` (NSOpenGLContext on the main view, OpenGL 2.1); iOS: `uirelays_gl_*` in
  `uikit_backend.m` (EAGL, a CAEAGLLayer view over the app's, its framebuffer bound in
  `gpuReady`); SDL 2 and 3: the window made with `SDL_WINDOW_OPENGL`, the SDL renderer let go of
  as the GPU starts. `gpuWhyNot` (gfxgpu) says why it did not, for `gpuDescription`.
  `framePicture` while the GPU draws: `gpuPicture` (from the kept frame or the screen's kept
  buffer; else drawn again between frames -- never mid-frame: `presentedDraw`).
- Masks and lenses on the GPU (0.99.3): `ckMaskSave` copies the corners' pixels on the GPU,
  `ckMaskCut` puts them back by `FxCut` (fx 7, `cornerCover`'s sum); a lens's rim by `FxLens`
  (fx 8, `lensWarp`'s) after `glassMake`. `gpuReadBacks` counts what was still read back;
  `tests/test_golden.nim` holds it at 0. On a see-through frame (`transparentFrame`) the glass's
  shaders blur its alpha too (`uAl`) and `weighedDraw` mixes in two passes -- what is there
  kept 1 - the weight, then added -- as `mixPx` mixes all four (`tests/test_under.nim`).
  `backdropBlur` draws its cheaper form where the GPU has no shaders for it and where the CPU
  is slow at it (`blurCostly`; the tests' harness sets `cheapGlassAuto = false`).
- Live video (0.99.63, `src/retroui/livevideo.nim`, a file a system included into it: `_gst`, `_android`, `_win`, `_apple`, `_web`): packets in, the
  newest picture out, no queue behind it. What is common -- numbers, tags, the key pictures asked for, the counts -- is in the one file and is tested with a decoder made up
  (`tests/test_livevideo.nim`), then with the system's own on the kit's two small streams (`tests/data/media/live.h264`, `live.h265`);
  `tests/android/livecheck.sh` and `tests/web/run.sh hands` do so on a device and in Chromium.
- A video into the GPU's texture (0.99.2, Android, `src/retroui/videotexture.nim`): the kit makes
  an external (OES) texture, `RetroMedia`'s `tex*` calls put a SurfaceTexture on it -- on the
  app's thread, where the context is current: `updateTexImage` must be called there -- and the
  kit draws it into a texture of its own for `gpuShowTexture`. Its own little program is
  compiled there (GLSL ES 1.00, the extension's line first). Built, not yet run on a device.
  (0.99.4) `videoSurface(key, r)` is the same texture with no player of the kit's: `RetroMedia`'s
  `texOpen` with an empty path makes the SurfaceTexture alone, `RetroMedia.surface(key)` hands its
  Surface to another's player, `onSurface(key, runnable)` is run each time it is made (first,
  and with a new context: `texAttach`), `surfaceSize` says its pictures' size. macOS and iOS:
  `drawPlayerVideo` wraps any AVPlayer (`mediaav.wrapPlayer`: the item retained while the output
  is on it, an output moved to a new item) and draws its BGRA pictures as a bitmap.
- Presses said (0.99.4, `core.nim`): `recordHit` runs `coverCheck` in a debug build -- a control
  wholly over controls asked before it in its layer, not its parts (`partOf`: half its size or
  less, mostly inside, its middle inside, in its container or deeper -- the press search walks
  them innermost first) and not in another window, dialog or sheet (`surfaceOf`: `nkWindow`,
  `nkDialog`, `nkSheet`) -- and `coverReport` says it at the frame's end once a site (`callSite`:
  the first line outside the kit and Nim's library, the kit's line beside it). Not said with
  `whole`, in `covering(...)` (`coverMeant`), or for one put on top again (`hitOnTop`). A
  warning from a kit control is the kit's bug: make the part a part, ask the whole with
  `whole = true`, or cover in `covering`. `takePress()` is gone (0.99.31: an `{.error.}` template
  that says what to write): the kit's own presses anywhere take `takeAnyPress()`, a control
  `takePressIn(r)`. `lastPress` (the press search in
  `frameSetup`) and `showPresses` (`inspect.nim`'s `drawPresses`, on `LayerTip`).
- A test's run (0.99.4): `setTestMode`/`RETRO_TEST` -- `startApp` takes no kept frame, place or
  window size and does not grow the window by the scale; `restoreAppearance` brings nothing
  back. `kioskScreen()` (the screen driver, `-d:kiosk`): a kept `look.size` never applied.
- Scrolling (0.99.4, `core.nim`): `scrollFeel` (`platformScrollFeel`: its `flingTau` in
  `scrollTick`, its `overscroll`, `pullResist` and `springMs` in `widgets.pullStep`), and
  `scrollSnap` -- `panAxis` asks `snapGoal` as a finger lets go and glides there (`dur`:
  `snapMs`). A scroller of the kit's that should rest on items asks `scrollSnap` each frame
  before `scrollPan` (`posterShelf(snap = true)`, `heroBanner` with `paging`). The `grid`'s rows
  are a scrolled view (`noteScrolled` over its body less the frame's shadow column).
- The kit's own state across `retrokit run --live` (0.99.4, `keep.nim`, imported by `retroui`
  for its start alone): `widgetStates` saved as "retroui.kit" with the focus, put back in the
  first `beginFrameHooks`. A widget's memory that must come back keeps it in `WState`'s fields
  (scroll, caret, `aux`, `buf`), not in a table of the module's own.
- The stream's player (0.99.4, `packages/retro_exoplayer`): `ExoGlue.java` (open's arguments in
  order: key, url, autoplay, headers as "Name: value" lines, light, the sound's and the
  subtitles' languages, under, texture, hidden, cues, the time out in ms -- 0.3), the FFmpeg
  extension's Java in
  `packages/retro_exoplayer/src/android/ffmpeg/` kept by name for Media3's renderers, everything else shrunk and moved
  under `org.retro.exoplayer.lib` by R8 in `build-dex.sh` -- Media3, ExifInterface and Guava from
  `GUAVA_JAR` where Maven Central is out of reach (here: Maven's own `guava-*-jre.jar` and
  `failureaccess`, an android.jar from Google's `platform-35` zip; `-dontwarn org.jspecify.**` for
  Guava 33.4). Media3's decoder buffers keep their names too: `libffmpegJNI.so` registers its
  methods by them (0.3: renamed, the library did not load, AC-3 was silent). `test_glue.nim` checks
  the dex has HLS, DASH, the FFmpeg classes, those buffers by name and the kit's `RetroMedia`;
  `THIN=1` makes `packages/retro_exoplayer/src/android-shared/` (ExoGlue alone: `-d:exoplayerShared`). The player posts
  its state when it changes ("state", "sounds"): never ask Java each frame from Nim. CI's emulator
  plays an AC-3 film through it (tests/android/streamcheck.nim, FFmpeg built for x86_64 there). The kit's side on macOS and iOS: `mediaav`'s
  `openStream` (an AVURLAsset with `AVURLAssetHTTPHeaderFieldsKey`), `mediaTracks` and
  `chooseTrack` (the item's media selection groups, asked once it is ready), `cueText` (an
  AVPlayerItemLegibleOutput whose delegate, `RetroCueDelegate`, writes into a shared table on its
  own queue -- no Nim strings made on that thread).
- Notifications' buttons in place (0.99.4): `RetroActivity.placeActions` registers a receiver
  (not exported) for `<package>.RETRO_NOTIFY_ACTION`; `addNotifyActions(..., inPlace)` makes
  broadcast PendingIntents to it; it checks the app's action key, queues the action and calls
  `nativeWake` (registered in `android_glue.c`, which wakes the looper).
- A crash's frames named on the device (0.99.4): `retroapk` writes `symbolTable(readElfSymbols(
  lib))` as `assets/retro-symbols/<abi>.txt` before stripping; `desktop.namedFrames` finds the APK
  in `/proc/self/maps`, reads the table with `zipEntries`/`readEntry` and `symbolizeWith`s the
  fault log before the "stopped" screen shows it.
- Real devices (0.99.4): `devices.yml`'s `devicecheck` job builds the device check with
  `retroapk --game-loop` (an intent filter for `com.google.intent.action.TEST_LOOP`;
  `RetroActivity.gameLoop` sets `RETRO_TEST_LOOP` and `RETRO_TEST_LOOP_FD`), runs scenarios 1 and
  2 in Firebase Test Lab, and `tools/ftlresults.py` reads `results_scenario_N.json` back.
- The GPU's main shader in 16-bit floats (0.99.4, `gfxgpu.compileAs(..., half = true)`): the
  fragment shader's default precision mediump, its places (`vUv`, `vPos`) highp; desktop GLSL
  1.10 gets `highp`, `mediump`, `lowp` defined to nothing.
- The GPU's backends (0.99.5, `src/retroui/gpubackend.nim`): gfxgpu asks only `be` (a
  `GpuBackend`: textures, the frame's batches, a target, a clip, a clear, `copyOut`, `fx` passes,
  `readBack`, `present`) -- never OpenGL itself, but for what only OpenGL does (the filters,
  ink, the 3D view, `gpuCompileProgram`), each behind `be.api == gaGl` (`gpuFiltersReady`).
  `gpugl.nim` (included by gfxgpu), `vkdirect.nim` (included by vulkan.nim after vkframes,
  whose images, ring, slots, swapchain and render pass it uses), `metal.nim` with
  `metalbackend.m` (Objective-C, ARC, its C functions `retro_mtl_*`; `Vtx` and `Batch` are
  checked to be the sizes it reads), `d3d12.nim`/`d3d11.nim` with their C (0.99.6), `webgpu.nim`
  with retro.js's `RetroWg` (0.99.6). Each registers its maker in `gpuBackendMakers` as it is
  imported; `startGpu` tries `gpuApisTried()` in order, each through `startWith` (started, its
  `info`, the software check, the first frame drawn and four pixels read back), the reasons of
  those passed over kept for `gpuDescription`. Rows: a target's are OpenGL's (memory row 0 at
  the bottom, Vulkan's clip -1); Metal's, Direct3D's and WebGPU's vertex shaders are compiled
  with RETRO_FLIP_Y, and each turns the frame round only as it shows it. What a backend makes
  ahead (Vulkan's pipeline cache, Metal's binary archive) goes into `gpuCacheFolder` with the
  driver's and `gpuKitVersion`'s names in it, the others let go of. Whether a frame can be drawn
  is the backend's to say (`be.ready`), never the driver's OpenGL relays (`gpuRelays`: not
  started when another API draws -- every frame was skipped, the window black, while the tests
  drawn off the screen passed): a change to how frames reach the window is checked on a window,
  `test_vkwindow` under Xvfb (CI's Vulkan step), the live check on macOS and Android.
- The GPU's shaders (0.99.5): edit only `src/retroui/shaders/*.vert|frag` (GLSL 4.50: textures
  and samplers apart, the numbers in a push-constant block or a uniform block, as floats in the
  block's order), then `python3 tools/shaders.py` (glslangValidator, spirv-val, spirv-cross,
  naga) remakes `gpushaders.nim`, and `python3 tools/shaders.py --dxbc` (0.99.37; Wine and
  mingw here) remakes `d3dbuilt.nim`, the HLSL as DXBC -- `--check` fails until it has. The WGSL is made from the SPIR-V as Vulkan draws it (naga turns
  the clip space itself: from the turned one it was drawn upside down), its push constants made a
  uniform block (group 1) and every `textureSample` a `textureSampleLevel(..., 0.0)`. CI runs
  `tools/shaders.py --check` (examples/effects too). An app's own shader (0.99.34) is
  `tools/shaders.py --effect file.frag`: its `effect(uv, px)` after the kit's head (`uSrc`,
  `picture`), its module `<name>fx.nim` with every API's code; `effects.nim` draws it through
  `GpuBackend.effect` -- a new backend gives it one too (its programs kept apart from the kit's:
  `PrAll` in the C backends, a pipeline key of its own in Vulkan) and `test_effects` runs on it.
  A backend's own checks: `VK_INSTANCE_LAYERS=VK_LAYER_KHRONOS_validation
  RETRO_TEST_GPU_API=vulkan` for test_golden, test_gpuscroll, test_under, test_canvasgpu,
  test_gpubackends, test_vkupload (it must say nothing); `RETRO_TEST_GPU_API=metal
  MTL_DEBUG_LAYER=1` on a Mac (CI's macOS job; the Objective-C is not compiled anywhere else);
  `RETRO_TEST_GPU_API=d3d12`/`d3d11` (and test_gpuwindow) on Windows or under Wine; a page's
  `?testgpu=webgpu`. The harness keeps a test on the CPU until it asks for the GPU (Windows and
  macOS always have a device: a backend off the screen would start at the first frame). Vulkan:
  a copy is never recorded inside a render pass; a pass that draws the whole target clears it
  (`vdPassClear`), one that draws a part loads it.
- Vulkan on a driver of pixels (0.99.7, `vkdirect`'s `vdPixels`): where the driver's window is
  none Vulkan's window code takes (the Wayland driver: the protocol is the kit's own; the screen
  driver) and it gives `GpuRelays.gpuPixels`/`gpuPixelsSize`, the backend draws off the screen and
  reads what changed into the driver's buffer at each frame (`vdReadInto`: one copy for all the
  parts, one wait). Check it with tests/test_vkpixels.nim under the validation layer and
  `sh tests/wayland/vkcheck.sh` (weston headless, `apt install weston`; the screen driver into a
  file, compared with the CPU's to the byte).
- What a frame sends the GPU (0.99.7): new pictures and new shapes' masks past `gpuUploadBudget`
  wait for the next frames (`spend` in gfxgpu; a placeholder drawn, the rectangle in
  `gpuDeferred`: its tiles not taken as shown, `shownHash` 0 so the next frame compares them, a
  frame asked for -- `gpuMoreToSend`). Text is never held back; what must be whole (`gpuPicture`,
  the self test) runs outside `gpuPresent`, where the budget is unlimited. A scrolled view's rows
  move through one texture kept (`moveTex`). Each backend may make ahead what a frame asks for
  (`GpuBackend.warm`, Vulkan's `vdWarm`: called between frames while nothing moves, from the core's
  poller) -- never make a pipeline in the middle of a frame that could have been made before.
- The core's pollers (0.99.7): a poller is in `idlePollers` only while it has work (`pollerOn` at
  each frame's end): with none there, the app waits for input in one wait, not one every 50 ms.
  Held work (`runWhenStill`), the GPU's made-ahead (`gpuWarmStep`) and the glyphs of lines just out
  of view (`prepareTextAhead`) run there, and only while `pageMoving()` is false.
- The GPU's start guard (0.99.7, gfxgpu's `readGuard`/`writeGuard`): "starting <API>" while it
  starts, "failed <API> N" for each API that stopped the app as it started; `guardCheck` after each
  frame clears it once a frame is shown and 3 seconds passed. Never remove `gpuGuardPath` by hand:
  `guardOff` (a start that said no, a lost context: not counted) or `guardDone`.
- A swapchain's semaphores (0.99.8, `vkframes`): what a frame's drawing signals for its present
  is the acquired image's (`gSwapDrawn`, one an image), never the frame slot's -- a present holds
  it until that image is acquired again. Run the Vulkan tests under a validation layer as new as
  CI's (Ubuntu 26.04's 1.4.341: an older one does not see swapchain reuse).
- A `winapi` function is declared at a module's level, never inside a proc (0.99.8: the first of
  its DLL links the import library with a `passL`, which Nim 2.6 takes only there;
  tests/test_winimports.nim finds one). A C or Objective-C function of the kit's own never takes
  a name the system's headers have (`pipe`: unistd.h -- every Apple build failed from 0.99.5 to
  0.99.7); a change to `metalbackend.m`, `metalframes.m` or the Cocoa driver is checked against a
  macOS SDK where there is no Mac (`clang -target arm64-apple-macos13 -isysroot SDK
  -fsyntax-only` over what `nim c --os:macosx --cpu:arm64 --compileOnly` makes).
- Canvas2D's paths (0.99.8): a path read in place (`pathFor` gives a pointer, `cur`/`startsSub`
  index it -- `[^1]` on a path passed by value copied the subpath), points' lists taken from and
  given back to `sparepts` (`clear` a path, never `PathB()`), polygons filled from `polyKept`.
  tests/test_noalloc.nim holds 12 Lottie animations under 400 allocations a frame.
- Hot reload (0.99.8, `retroui/hotreload`, `retroui/hotbuild`): built with -d:retroHot, `app`'s
  block is `retroHotView` (exported) run by `hotFrame`; a library of the app's `@m` objects linked
  with `-Bsymbolic` takes every other name from the running program (`-rdynamic`, nimbase.h's
  `N_LIB_PRIVATE` hiding none). Its start (`NimMainModule`) is run for the app's variables, and
  `app` there jumps back to the loader (`hotStop`: a `longjmp`) -- the main module's start ends by
  letting go of every module's variables, the running kit's too, and an exception out of it is
  reported as not caught. A library is never let go of.
- What is handed to a C library that keeps it outlives the call (0.99.5): xcb counted the
  Present queue's events into a local of `presentReady` long gone (`presentStamp` now).
- The drivers without a library under them: `drivers/wayland_driver.nim`
  (Wayland's protocol in `wlwire.nim`, shared memory in `pixbuf.nim`,
  fonts through `ftfonts.nim`, keys through `xkbload.nim`; cursors and key
  names shared with X11 in `cursorart.nim`, `keysyms.nim`),
  `drivers/fb_driver.nim` (DRM/KMS, the framebuffer, evdev: the ioctl
  structures are Nim objects whose sizes the kernel checks -- keep them
  exact), `drivers/web_driver.nim` (WebAssembly), `drivers/term_driver.nim` (0.99.34: a
  terminal -- kitty's pictures or half-block cells, xterm's keys and SGR mouse; its parser and
  its cells tested without a terminal by `test_termdriver`, its terminal put back on the way
  out). `backend.nim` picks the Linux driver (`useScreen`, `useTerminal`, `RETRO_DRIVER`).
- **The web build:** `src/retroweb.nim` carries `src/retroui/web/libc` (the
  C library: only what Nim's C and the kit call; a missing function shows
  as wasm-ld's "undefined symbol", or at run time as an import the page
  lacks) and `web/retro.js` (the page: files, input, sound, video, fetch,
  the iframe web view, the system's calls in `call(name, arg)`, the
  threads' workers; `rw_window_size` says too whether the screen takes
  fingers -- `ScreenLayout.touch`, without which a finger's drag is a
  mouse's and scrolls nothing); `tests/web/run.sh` checks both in Chromium, with and
  without threads, and `tests/web/node.sh` runs headless tests as
  WebAssembly under Node. A web build is 32-bit: `when defined(wasm)` for
  what differs, and `tests/run32.sh` before a release (`int` overflows show
  there). Threads (`--threads`): `web/libc/threads.c` (futexes; the page's
  thread spins and serves the workers' calls, `rl_thread_serve`), the heap
  behind a lock (`alloc.c`), `RetroThreads` and `threadWorker` in retro.js
  (each worker a mailbox of shared memory; an import a worker does not do
  itself the page does for it). Each worker has a fetch worker of its own (0.99.1: `fetchWorker`
  in retro.js, reached through a MessageChannel): an answer streamed into a ring of shared memory
  (`rw_stream_*`), a picture decoded (`rw_image_*`: WebCodecs' ImageDecoder first, whose frames
  are copied as they are -- a canvas in a worker waits for the page's thread, which may be
  waiting for this one). The OffscreenCanvas presenter (`presentWorker`) puts the frames of a
  build with threads (0.99.2: by default; `?offscreen=0` keeps them on the page's thread); the
  WebGPU one (`startGpuPresent`, `presentGpu`, `?webgpu=1`) is asked for. Code that differs with threads:
  `compileOption("threads")` -- a build without them must still compile.
  A new import that a worker can do itself (no DOM) goes into its `local`
  list. The GPU renderer in a page (`--gpu`, `?gpu=1`):
  `drivers/webgles.nim` hands out OpenGL ES 2's functions by name, each a
  call to `rw_glu` -- retro.js's `glu` on the canvas's own WebGL 2, the
  same `glRun` as the 3D view's `gl3` (an op number each, the objects kept
  by number); a function the renderer starts to use needs its op on both
  sides, and `tests/web/gpu.js` compares the GPU's frame with the CPU's. An exported Nim proc called from the page catches every exception
  (Nim's goto exceptions would leave the error set and stop the next
  frame). The system's features (`retroui/system`, `docs/system.md`): a
  new one is a `call` name in retro.js, a branch in each system's part of
  the proc, a line in docs/system.md's table, and a check in
  `tests/web/webcheck.nim` and `tests/test_system.nim`. The page (0.96) runs
  under a CSP (`script-src 'self' 'wasm-unsafe-eval'`): nothing of retro.js
  may need `eval`, `new Function` or an inline script; each script and
  `.wasm` carries its hash (`sri` in retroweb.nim) -- a file written into the
  page after the hashes are made would be refused. A frame's colors are
  swapped by the WebAssembly (`retro_rgba`, `retro_swap_rb` in
  web_driver.nim), not by JavaScript. Flavors of the build (`cflagsFor`,
  `libcObject`): the page's, threads, `player` (no SIMD, no threads, the
  math in C: `RL_CMATH`, `cmath.c`) and `wasi` (`RL_WASI`: `wasi.c` is the
  C library's files and its `_start`; no import of the page). A function the
  C library adds for the page must have its WASI side in `wasi.c`, or a WASI
  program links an import no runtime has.
- **Outside the browser** (0.96): `retroui/player` runs a `--player` build on
  wasm3 (`src/retroui/vendor/wasm3`, MIT, as it came; `playerlink.c` links
  every import the Player answers, the others answered 0): the page's
  `rl_*` and `rw_*` imports done by Nim in `player.nim` -- a new import the
  page gets needs its line there, or a Player app gets 0 from it.
  `src/retroplayer.nim` is the Player's window; `retrokit play` builds it.
- **Retro packages** (0.96, docs/packages.md): `retroui/glue` (`retroGlue`,
  `glueCall`, `onGlue`, `glueView`) and `retroui/gluemarks` (the marks in
  an app's C, read by `retroapk` and `retroweb`: only an imported package
  leaves one). Android's side is `tools/android/RetroGlue.java` (the
  `glue.*` calls; `RetroGlue.post`, `view`, `forget` are what packages'
  Java calls -- keep their signatures, packages are built against them);
  the page's is `Retro.glue` and the `glue.*` cases of retro.js's `call`.
  The packages in `packages/` are separate Nimble packages: the kit never
  imports them; a package's `classes.dex` is made by its `build-dex.sh` and
  kept (`retro_exoplayer`'s holds Media3 and Guava, shrunk and moved under
  its own name by R8: its NOTICE.txt and THIRD-PARTY-NOTICES.md say so).
  `retro_geckoview` (0.99.32) is the exception: its `classes.dex` is built against GeckoView
  from Mozilla's Maven by its `build-dex.sh` and not kept (`.gitignore`): CI builds it, then
  Retro Navigator's arm64 APK with GeckoView taken by `retroapk --maven` -- this machine cannot
  reach that Maven. Its engine answers "info" as `RetroWeb` does (`webInfoState` reads both);
  its built-in web extension is `packages/retro_geckoview/src/android/assets/retro-gecko` (`retroapk` puts a Java
  folder's `assets/` in the APK); its page is drawn by GeckoDisplay into a SurfaceView the kit
  lays out (`glueView`, through the engine's `place`), never GeckoView's own View.
  `retro_cef` (0.99.20) is built against a CEF distribution never kept in the repository
  (`get-cef.sh` fetches it in CI, `-d:cefRoot`); without one it builds to nothing. Its C structs
  are CEF's own (`importc` with their headers: the C compiler lays them out); a Nim proc's name
  that reads as one of CEF's to Nim (`cefShutdown` is `cef_shutdown`) is renamed. A struct
  newer CEF starts with `size` gets it set when the headers say so (`sizedIn`, read as it
  builds; `nim check` does not run that read, a build does).
  `retro_shizuku` (0.99.34) calls Shizuku's API by reflection (`RetroShizuku.java`, no jar of
  Shizuku's to build against; the app adds Shizuku's API and provider with `retroapk --maven`):
  the kit's `sysmon` reads the whole phone's processes through it (`privilegedShell`).
  Retro Designer adds a package's controls from its `designer.nim`
  (`packageControls` in values.nim), built in by `retrokit designer`.
- **Maps:** `tilemap.nim` (the widget, sources, cache, workers), `geo.nim`
  (services: each provider's request and answer in one `case`, the tests'
  answers in `tests/test_tilemap.nim`), `mvt.nim`, `pmtiles.nim`. A new
  service adds its request, its reader and a saved answer to the test.
- **3D:** `view3d.nim` (scene, nodes, clips, skinning, the CPU's lit
  triangles), `view3dgl.nim` (the GPU's: included where OpenGL is),
  `gltf.nim` (read and write; every index and size checked through `item`,
  `view`, `fits`: keep them). `tests/carscene.nim` is the test car.
- **Store packages:** `sign.nim` (DER, CMS, JAR, Authenticode, time
  stamps), `msix.nim`, `macapp.nim` (bundles, `.icns`, the ad hoc
  signature, `.ipa`); `retroapk.nim`'s `protoXml` and `protoResources`
  for App Bundles. Check a change with `sh tests/store/linux.sh`
  (osslsigncode, jarsigner, bundletool, rcodesign); Windows and macOS
  check theirs on GitHub (`tests/store/windows.ps1`, `mac.sh`).
  `linuxpkg.nim` writes the .deb, .rpm, PKGBUILD and install.sh with no
  tool installed (`retrokit linux`): check a change with `dpkg-deb -I -c`
  and `rpm -qip`, `rpm -K` (both digests OK) and `rpm --root DIR -ivh`.
  `install.nim` is the app installing itself for the user (no package).
- **The web view's two ways:** `webbind.nim` makes a Nim proc a function
  the app's pages call (`retro.call`; the macro reads its parameters, the
  TypeScript is made at run time by `tsOf`); `htmlview.nim` carries the
  calls (`takeCall`: the view's token, its page trusted -- the app's own
  or `webTrust` -- then the handler). A page's script must never be able
  to pretend what the engine says: full screen, the block list's count
  come from the engines (`WebNativeState`), not from page messages.
- `tools/compare/` -- Hello in egui, iced and Slint, and `compare.sh`
  measuring them and the kit the same way (memory, size, CPU); the `list`
  scene in egui, iced, Slint and silky (`egui-list`, `iced-list`,
  `slint-list`, `silky-list`: docs/benchmarks.md, "Beside other kits" --
  measure them at one sitting, a column is compared within one table).
- `tools/bench.nim`, `tools/bench.py` -- the kit's own benchmark (start,
  memory and processor at rest, a list, a dashboard, a document busy):
  `python3 tools/bench.py` writes `docs/benchmarks.md`; run it again when a
  change could cost speed or memory (`--profile`: where each frame's time
  goes too, from `retroui/frameprof`). `sh tools/appbench.sh` measures the
  apps themselves (size, first frame, memory at rest and at most, the
  processor at rest; 0.99.21: every example, drawn by the CPU and by the GPU --
  `APPBENCH_PATHS="cpu gpu"` --, the GPU's draw calls and pixels sent a frame)
  for the page's last table (the Performance workflow's `apps` job runs it); its smoke run clicks at
  random, so run it as a user of its own (`APPBENCH_PREBUILT=1` measures
  programs built by another).
- `docs/syntax.md` -- the study of the syntax: every form as a whole program
  with a picture of what it draws. The programs are `tools/syntaxshots/ex/`
  (the page's code plus `#>` script lines and `mark` lines it leaves out);
  `sh tools/syntaxshots/make.sh` remakes `docs/syntax/*.png` and checks the
  page's code is the programs' (needs Pillow). `docs/syntax/frame-loop.png`
  is drawn by hand.
- `tutorials/` -- the lessons, easy to advanced. Each step is a whole
  program (`tutorials/LESSON/stepN.nim`, with `#>` script lines the lesson
  leaves out; `#> build-only` for those built, not pictured), shown in the
  lesson's README.md as it is. A step builds by itself with `nim c` as a
  reader copies it: the picture's own calls (`mark`) go in an indented `#> `
  line, a comment there, code only in the picture's build (issue 13: bare
  `mark` lines broke every step that had one). `nimble tutorials` (`sh
  tools/tutorialshots/make.sh`) remakes the pictures and builds every
  step for every system; CI checks the lessons show their steps' code and
  that each step builds alone.

## Before you change anything

1. Read `docs/everyday.md`, the top of `CHANGELOG.md` and the module you touch
   (every exported symbol has a `##` doc comment).
2. Build what you touch and run its tests:
   `nim c -r --hints:off tests/test_<name>.nim`; the whole suite is
   `nimble test` (all must pass before a commit; `sh tests/runall.sh`,
   as many at once as there are cores, a log each in `build/tests`; a
   test named "flaky" failed with the others running: find why -- a
   fixed port, a shared file, a timing -- rather than leave it). A new
   test goes into `retroui.nimble`'s test list, or CI never runs it:
   `tests/runall.sh` fails on a `tests/test_*.nim` left out of it
   (`test_uia` alone, Windows' own). A
   change to the
   Android driver (`uirelays/drivers/android*`): `sh
   tests/android_mock/run.sh` too (the driver on a fake Android; a new
   NDK function needs its fake in `tests/android_mock/mock_android.c`).
   A C file compiled into Android apps (`{.compile.}` under `androidApp`)
   includes only headers the sysroot `retroapk` carries has: built with
   the NDK alone, it breaks every app built without it (0.99.12's
   `vkvideo_android.c` and `vulkan/vulkan.h`). A header it lacks goes
   into `tools/android/mksysroot.sh`, pinned, and the archive is made
   again; `tests/test_apkclang.nim` builds an APK with
   `--toolchain:clang` and that sysroot in every run of the tests.
3. A change to a driver, the drawing or the web view: the live check too
   (`tests/live/livecheck.nim` on a real window; it ends with 0 when every
   check passed). A change to how one of its pages draws: `sh
   tools/live/makeref.sh`, then look at `tests/live/ref` before it is kept.
   GitHub runs it on every system (`.github/workflows/systems.yml`) on a
   push to `main` (the only branch: no `next` to try it first).
4. Before a release, run the tests under the sanitizers too (the command
   is at the top of `tests/lsan.supp`); a leak found goes into
   `test_hardening`. Also `python3 tools/writecheck.py`, `python3 tools/addcheck.py`, `python3 tools/pragmacheck.py`, `python3 tools/maccheck.py`, `python3 tools/uikitcheck.py`, `sh tools/stackcheck.sh`, `python3 tools/arabiccheck.py`
   and `python3 tools/namescheck.py` (every module the docs name, imported together: no type,
   constant or variable under one name in two of them -- a new one takes a name of its own,
   `PBox` beside Board's `Box`), `python3 tools/exportdocs.py` (0.99.20: every exported routine
   has a `##` doc comment under its signature) (all on GitHub too), **`python3 tools/apicheck.py check`**
   (what an app of the last release used is still there and takes what it took, and no name
   spelled two ways -- Nim reads `checkBox` and `checkbox` as one, 0.99.20:
   `docs/api.txt` is that release's list; a change on purpose goes in `docs/api-breaks.txt`
   and the CHANGELOG, `docs/stability.md`), then `python3 tools/apicheck.py write` for the
   next release's list and the kit's own calls (`docs/api-own.txt`), `nimble fuzz`,
   `sh tests/run32.sh` (and `RETRO32_UBSAN=1`), and the checks of what
   changed: `tests/web/run.sh`, `tests/web/node.sh`, `tests/wayland/run.sh`, `tests/term/kittycheck.sh`,
   `tests/kiosk/run.sh`, `tests/gtk4/run.sh`, `tests/store/linux.sh`. GitHub runs the long ones
   every night (`.github/workflows/nightly.yml`: sanitizers, long fuzzing,
   every reader under libFuzzer (`sh tests/fuzz/libfuzz.sh`; a reader
   changed: run its targets before the release, then `-32`), 32-bit, WebAssembly, the tests
   three times over, ten apps soaked); a crash's input is in the run's
   artifacts. A security pass by AI agents: `sh tools/strix.sh` (Docker
   and an AI service's key; Actions > Strix by hand) -- what it reports
   is fixed like a test's failure, after it is shown real. A soak judges what the app holds
   (`heapHeld` after its caches let go, less `heldAccounted`: what it holds on purpose, its
   open documents), never what the system shows as used: an app that keeps documents of its
   own sets `heldAccounted` to their size. An app changed: `sh tools/soak.sh 10 APP` (ten minutes of
   random input, its memory watched; as a user of its own: the clicks
   delete what they reach) -- a fault it finds has its stack in a build
   with `--stackTrace:on --lineTrace:on` and the same `RETRO_SMOKE_SEED`. The media
   (`mediagst`, `videoView`) changed: `xvfb-run -a sh tests/streamsoak/run.sh` (a live HLS
   stream watched four minutes, its memory per minute). Built with `-d:retroSanitized` there, a
   test's limit of time or memory allows for the sanitizers (some 7 times
   slower, freed memory kept a while). A workflow installs Ubuntu packages
   with `sh tools/apt.sh PKGS` (never `apt-get` itself): it tries again
   when a mirror does not answer, and gives a runner with no Ubuntu
   archive among its sources Ubuntu's own (Playwright's `--with-deps`
   after it finds them too). Playwright, and with it Chromium, is held at one version in the
   workflows (0.99.8: 1.63.0, Chromium 158 -- 159's SwiftShader lost WebGPU's instance): raise it
   by hand once `sh tests/web/run.sh` passes on the new one. A step's name with ": " in it is
   quoted -- unquoted, the file is no YAML, and GitHub runs none of its jobs and says nothing
   (0.99.18's nightly; CI now reads every workflow first; `actionlint` finds it too).
5. Before every release, **`sh tools/uirelays.sh merge`**: what
   nim-lang/uirelays has new merged into the `uirelays` branch, then
   `pull`, and what it changes in retroui fixed and tested (the upstream
   commit merged goes into `src/retroui/uirelays/VERSION`); it says when
   the branch has upstream's last commit already. Also look at upstream's
   open pull requests (`git ls-remote https://github.com/nim-lang/uirelays
   'refs/pull/*'`) for a fix retroui needs before upstream takes it.
   Then **`sh tools/cicheck.sh`**: what GitHub's CI runs
   (the return check, the warnings, the tests, a short fuzz, the fake
   Android, WebAssembly under Node, the tools, the programs in subfolders
   found from their config) -- all must pass; a release never goes out
   with a CI step not run here. **From a clean clone:** the commit cloned
   into an empty folder, and the tests that read files of their own
   (`tests/data`) run there, the new ones as 32-bit programs too
   (`sh tests/run32.sh test_...`) -- a file `.gitignore` names is on this
   machine and not in the commit (0.50.0's test APK was not, and failed
   GitHub's tests on every system). **No warnings:** `sh tools/warncheck.sh`
   checks the kit's own files as every system builds them (Linux, Termux,
   an Android app, Windows, macOS, iOS, the web with threads and
   without), the examples and the tests. A module imported for what it
   sets up when imported (photodevelop, photoshapes, photostyles,
   photodeep, photohdr, rawformats, parallel: they fill retroui/photo's
   and codec's hooks) is never taken out for an "unused" warning: it is
   imported between `{.push warning[UnusedImport]: off.}` and `{.pop.}`,
   with a word on what it sets up (`tests/test_photoapp.nim` checks Retro
   Photo's); an import used on some systems only is imported under the
   same `when` as its use, an early `return` for one system gets an `else`
   for the rest. A program in a subfolder of `tests/` or `tools/` finds the
   kit through that folder's `config.nims` (`thisDir()`, not
   `$projectDir`).
6. A change to an Android app or to `tools/android/*.java`: `nimble
   emuapks` and `sh tests/android/apps.sh` on an emulator when one is
   there (the systems workflow does it on Android 11, 15 and 16, and presses Back once the
   live check is done); Java changes
   need `sh tools/android/build_dex.sh` (javac, `dx`, an android.jar) and
   the regenerated `src/retroui/androiddex.nim` committed. A native crash
   there is named: the emulator's APKs are `--debuggable`, and a stripped
   APK's names are in `APP-symbols/` beside it (`retrokit symbolize`).
7. A change to an app, to how frames run (waking, carets, drawing) or to a
   driver: **`sh tests/smoke/run.sh`** (`xvfb-run -a` before it on Linux
   without a screen) -- each app started for real (`RETRO_SMOKE`), its
   first frame timed, 3 seconds untouched measured, then driven by
   clicks and keys. An app at rest runs next to no frames: one that is
   busy while untouched (a widget that asks for a frame each frame, a
   setter that draws again when nothing changed) fails it, as a fault, a
   crash or a hang does. The systems workflow runs it on Linux, Windows
   and macOS. Then **`sh tests/drive/run.sh`**: the apps driven by their
   controls' names (`RETRO_DRIVE`), every tab and every menu, every page
   by Tab alone, no `&` letter used twice where one Alt reaches both --
   the window, a dialog (`TOUR_STRICT=1`: a finding fails it, as on the CI's Linux job);
   `build/drive/tour --touch APPS` as a finger finds them (too small, only
   under a mouse, a long press's menu). And **`sh tests/drive/tasks.sh`**: what a person comes
   to Retro Files, Retro DNS, Retro Music, Retro Mail and Retro Atelier to do, done through
   their windows and checked (a file on the disk, a message the stand-in server took, what is
   kept after a restart: `tests/drive/tasks/APP.txt`); a feature added to one of them gets
   its task there. A control drawn by hand (`interact` and its own drawing) is named for
   screen readers and the driver: `accessNode`, or at least a `tooltip` (its first line
   names it); a box with no label before it gets `accessName` -- the tasks find them by
   these names. For the controls themselves,
   `SHOTS_PROBE=file` (`tools/shots.nim`, `SHOTS_ONLY=` some,
   `SHOTS_PROBE_LOOK=glass`) tries every example of the guide with the
   mouse, the keys, the wheel and a finger, a line each: a lead to look
   at, not a verdict (an example's state carries from one try to the next).
8. To see what an app does, use it as a person would, by its controls'
   names: start it with `RETRO_DRIVE=7000` and `retrokit drive 7000 tree`
   / `click NAME` / `type TEXT` / `key ctrl+s` / `wait NAME` (each answered
   once the app has done it); in a headless test, `accessKeep = true` and
   `findNode(accessLast, "OK", {arButton})` with `nodeRect`. `RETRO_INSPECT=1`
   (or F12 in a debug build) says why each frame ran and which line asked
   for it -- the place to look when an app is not at rest. For a picture of
   an app in a given state (release pictures, a README), no port:
   `RETRO_SCRIPT="click:Add;type:Milk" RETRO_SNAPSHOT=out.png ./app`
   (`RETRO_SIZE` its size); `RETRO_PLAY` for a film of a feature.

## Rules

- **Nim 2.4.4 is the kit's compiler, and the oldest it takes.** Build, test
  and release with Nim 2.4 -- 2.4.4 since 0.99.27 -- (CI's main jobs, the APKs, the web pages, the
  releases' files); Nim 2.4.4 or later only (0.99.31: Nim 2.2 no more, on any system), and
  still no syntax newer than 2.4's (sum types, `{.cyclic.}` imports, `owned` refs); the checks for
  2.4's leaks (`tools/writecheck.py`, `tools/addcheck.py`) pass. A `{.threadvar.}` or
  `{.global.}` is written for **each** name (`tools/pragmacheck.py`): after a list it is the last
  one's alone. What runs on several threads at once has a test that does so and compares with one
  thread, run once under ThreadSanitizer (`tests/test_pagesatonce.nim`).
- **Every text Retro Atelier shows has its Arabic** in
  `examples/photo/lang_ar.nim` (the kit's own words in
  `src/retroui/lang_ar.nim`): a label, a menu item, a status message. One
  glued to a value (`"Could not open " & name`, `"Page " & $i & " of " &
  $n`) has its fixed parts as keys, their spaces kept: `tr` translates
  them. `python3 tools/arabiccheck.py` lists what has none and must say 0.
  Something drawn over a picture in the mirrored Arabic frame is drawn in
  `beginKeepSides`; a new drawing command that keeps positions of its own
  (in `imgArena`, as `ckTex` and `ckChecker`) is moved in `mirrorCmd` too.
- **The CPU and the GPU draw the same** (0.99.3): no drawing feature goes into one of them
  only. `tests/test_golden.nim` compares both (and Vulkan) with `tests/golden/*.png`; a change to
  how the kit draws that changes them on purpose makes them again with
  `RETRO_GOLDEN_WRITE=1 nim c -r tests/test_golden.nim` -- look at every picture before it is
  committed. A new effect costly on one side gets its cheaper form there (as `backdropBlur`'s,
  `blurCostly`). On Android, what a phone does that the fake cannot -- a keyboard, a view under
  the drawing, a resize, a screen reader -- goes into `tests/android/devicecheck.nim`, run in
  the emulator by the systems workflow; what a keyboard app does (`--ime`), into
  `tests/android/keyscheck.sh`. What an app asks of Java at rest -- its cache folder, a
  sound asked in a frame, the polls' garbage in Java (ART's `art.gc.bytes-allocated`), `notifyAt`
  with its process killed -- is `tests/android/javacheck.nim` (0.99.16), run there too, and on
  real phones and tablets as a Game Loop test in Firebase Test Lab (`devices.yml`, 0.99.17).
- **Speed is measured, before and after** (`retroui/frameprof`,
  `python3 tools/bench.py --profile`, `RETRO_TRACE`): a change made for
  speed says what it saved in the scenes' numbers, and a new stage of a
  frame's drawing gets a span (`profBegin`/`profEnd`, `profiled`) and its
  counters (`profCount`, behind `if profOn:` when they cost a loop). Off,
  the profiler is a test of one bool; it never writes unless asked (the
  inspector turns it on while its panel is shown). A frame's time is its own work: the
  wait for input in it is left out (`profWaitBegin`/`profWaitEnd` round the core's `pump`, 0.99.7);
  `startFrameReport` counts frames by page (`profPage`) and by what went on (`profState`, set by
  the core: a finger down, gliding, at rest). The CPU's glyph masks
  are kept two ways in 16,384 slots (`prepMask` in `gfx.nim`; "CPU glyphs
  rendered" counts those made anew: a frame at rest makes next to none). The
  GPU draws a rectangle as four corners and two triangles of a kept index
  buffer (`quadIndices`; written out as six where there is no
  `glDrawElements`), at most 16,384 to a call (16-bit indices).
- **Movement through `animated` or `retroui/motion`** (`sprung`,
  `presence`, `glided`, `dragSnap`, `staggered`, `fixedSteps`): they ask for
  frames only while something moves and are at their end at once when
  less movement is asked (`reducedMotion`). Not a `wakeIn` of an app's own
  every frame for a decoration -- an app at rest takes no time.
  `test_motion` runs them on a clock of its own (`inputRelays.getTicks`).
- **A question and what follows it is a flow** (`retroui/flows`): ask,
  wait for a save or a worker, go on -- written one after another in
  `flow(name): ...`, not as flags kept across frames. Its templates take
  their own names (`ownedFlow`, not an overload of `flow`: the compiler
  tries a body against a string parameter first and fails on `yield`), and
  build their steps through procs (a template's parameter named like an
  object's field replaces the field's name too).
- **AI goes through the user's own service, off until it is set**
  (`retroui/aiconnect`, `retroui/aichat`, `retroui/aiimage`, `retroui/comfyui`,
  `retroui/aivector`): nothing is sent before; what a service answers is
  data -- an SVG it draws is kept to shapes (`safeSvg`) before it is read; keys in `retroui/secrets`, never in a settings file. A tool
  that changes something `confirm`s (the assistant asks; Allow All for the
  conversation); a tool's change is one step to undo. Tools run on the UI
  thread (`aiTool`; `aiToolLater` when the work ends in a later frame);
  the request and an image service's work go on a worker (a job's closure
  copies what it needs). An app's assistant is `assistantPanel`, its
  window's controls `uiTools`; `publishTools` for agents outside
  (`retrokit mcp`). The tests speak to `tests/aimock.py`, never to a real
  service.
- **The device's own model is one more service, never bundled**
  (`retroui/llm`, `retroui/modelstore`, `retroui/devicemodel`,
  `retroui/meaning`): an app offers models through `modelStoreDialog` --
  downloaded when the user asks, into the models folder outside the app,
  their checksum checked; a model is never put into an APK or the
  repository. A model the store offers has a license that lets any app use
  it (MIT, Apache 2.0) and its SHA-256 from its maker's page. What a small
  model reads first it reads slowly: give it fewer tools (no enums of
  hundreds of commands), what changes last (`aichat` puts the context in
  the newest message for it), and less text. The tests use the small
  models of `tests/data/llm` (made by `tools/genllm.py`, against numpy's
  own reference: change a kernel, run it); a change to `simdllm.h` builds
  with `-f` (Nim does not see a header change).
- **Models of pictures run in jobs, on `retroui/nnet`'s own threads**
  (`retroui/nnet`, `retroui/vision`): the kit's `parallelFor` belongs to
  the drawing thread, so the runner has its own pool, one model at a time
  (`run` holds it); an app runs `depthOf`, `subjectOf`, `readText` in a
  `job` (or on the UI thread with `stop` ticking the busy box, as Retro
  Atelier's hooks do). A node's inputs are its own (moved at their last
  use, else copied): an operation may change or move them, never a
  weight. A new operation gets a graph in `tools/gennet.py` checked
  against onnxruntime; a real model, `tools/netcheck.py` then
  `tools/netcheck.nim`. The store's models of pictures are as its
  language models: downloaded when asked, checked, never bundled.
- **A clear window** (`transparentFrame`, `retroui/floating`'s
  `setTransparentWindow`): the GPU clears to (0,0,0,0) and keeps the frame's
  alpha premultiplied (`blendOver`, `maskAlpha` in gfxgpu: never write
  `gl.blendFunc(GL_SRC_ALPHA, ...)` or `gl.colorMask(1, 1, 1, 0)` there by
  hand); the CPU draws it once, as any frame -- only the tiles that changed,
  only the part shown (`frameShown`: a floating window's top left) --, its
  tiles cleared to 0 and every write keeping the alpha byte, premultiplied
  (0.87: `blend`, `mixPx`, the simdkit kernels and the blur carry it, a fill
  ORs in 0xFF000000; a new raster path must too -- test_v087 checks a frame
  drawn once against the same drawn over black and over white), sent as
  `argbPremultiplied`, which a clear window's driver puts as it is (the
  `setTransparent` relay: Android's glue, X11's 32-bit visual asked before the
  window is made, Wayland's ARGB8888 buffers, Windows' layered window, macOS'
  non-opaque window). Lent surfaces and subpixel text are off then. The
  floating window (`setFloatingWindow`) on Android is `RetroFloat.java`: a
  TextureView in an overlay window whose surface is handed to the
  NativeActivity in place of its own; touches on the controls' places
  (`controlPlaces`, sent as zones each frame they change) come in through
  `nativeTouch`, the rest drags the window. Its picture moving to that
  surface can lose the GPU's: `present` stops the GPU and starts it again a
  few frames on (three losses in a row, then the CPU), and the glue's swap
  makes the EGL surface again on the window there is now. Asked for a blur
  (`setFloatingBlur`, Android 12+), the window is a Dialog's -- the system
  blurs behind a window's background, rounded as its drawable --, else a bare
  view added to the WindowManager.
- **A blur of one flat color is that color** (`flatUnder` in gfx.nim, 0.87): before the glass
  material blurs what is behind a pane it asks whether only fills of one color lie under it --
  the window's own color, or nothing in a clear window -- and then draws the pane's body over
  it, made once and only drawn: no barrier, no tiles drawn again round it. Look under the
  pane only (a `materialBehind` card: what is on it came first -- `before`), and before its
  shadow. Keep any new see-through surface on the same path.
- **The app's end** (`endHooks`, run once by the last `beginFrame`): what must be written as the
  app ends goes there, while its variables are all there -- never in an exit proc alone, which
  runs after the main module's globals are destroyed (`keepState` crashed on Nim 2.2 and 32-bit
  that way); an exit proc may stay for `quit()` mid-run, guarded by a sentinel's `=destroy`.
- **Frames held** (`holdFrameHooks`, `framesHeld`): a module that knows nothing can be seen --
  the floating window hidden, a phone's dark screen -- adds a hook; `beginFrame` runs no timed
  frames while one says so. Hooks are called every frame: cache what they ask the system.
- **The system's parts** (`retroui/hardware`, `retroui/shell`, `retroui/personal`, 0.87): one
  shape -- `canX()`, `xAllowed()`/`askX()` where the user allows it, then the call -- and a
  table in their module's header and in docs/system.md of what works where. Android through
  `RetroHardware.java`, `RetroPersonal.java` (`javaStatic`) or a `part.what` system call
  (`RetroPart.call`); Apple through `objcSend` with global blocks for the system's answers;
  desktops through their own calls or a helper program run with `noWindow` (poDaemon on Windows
  only: on Unix it detaches and its output is lost). A permission it needs: `retroapk`'s
  `uses(...)` table, retroios' and macapp's usage descriptions.
- **What reads the pixels drawn before it is a barrier** (`backdropBlur`,
  `beginMask`/`endMask`: `ckBlur`, `ckMaskSave`, `ckMaskCut` in `gfx.nim`):
  the CPU draws a frame in phases between them (every band up to one, then
  it, then on), the GPU reads its pixels back there (`gpuBarrier`). A blur
  reads round itself, so what is drawn before it there is hashed into its
  key: while that stays the same its blur is kept (`blurKept`) and only the
  tiles that changed are drawn; when it changes, all it reads is drawn
  again (the GPU: the frame whole). A new kind of command that reads the
  frame goes the same way; `test_backdrop` checks a partial frame against a
  whole one, and the GPU against the CPU.
- **A terminal's program is read without waiting** (`retroui/terminal`):
  the pseudo-terminal non-blocking, watched with the window's events where
  the driver can (`addWaitSource`: X11, Wayland), else asked a few times a
  second while a program runs (another thread with work for the UI thread
  wakes its wait with uirelays' `interruptWaitEvent`, every driver natively); on Windows the pseudo-console's pipe is
  peeked. Between `fork` and `exec` only what is safe there (all the child
  needs is made before). `test_terminal` feeds sequences and runs `/bin/sh`.
  What the terminal says back goes to the program (`takeAnswers`): a sequence
  the app writes to it itself (`showPicture`) asks for no answer (kitty's
  `q=2`), or the answer would be typed into the user's shell. The kitty
  keyboard protocol's flags are a stack for each screen (the main one and
  the other), as kitty keeps them. A program in Termux (`androidShell`: the
  X11 driver) is watched as on Linux: only an APK's terminal is asked a few
  times a second. The child's signals are put back to their defaults before
  `exec` (what the app ignores, a shell's programs must not). A row with
  right-to-left letters is shown in the order `bidiInfo` gives (`bidiRow`:
  its cells reordered, each one's own column kept), a right-to-left run
  drawn as one text in its cells (Arabic joined, kept in its cells); what
  the program wrote, the chosen text, the cursor and the mouse's reports
  stay in the program's columns.
- **A rectangle with rounded corners is drawn by spans** (`roundRect`,
  `roundRectShaded`, `roundFrame`, `patchRoundRect`: a path command with
  `PathRound`, its radius in `size`, a frame's thickness in `mag`): its
  rows filled between the corners, only the corners' and a frame's sides'
  pixels worked out (`roundCover`) -- on the CPU by spans (`rasterRound`), on
  the GPU its middle and sides as rectangles and its corners as small masks
  kept by their shape (`gpuRound`; `roundMaskInto` when it has no middle). Its points still make the outline (the
  sides are read from them, mirrored or not); a shape that is not such a
  rectangle never carries the flag. The Glass look draws hundreds of them a
  frame. `roundRectShaded` shades the color, not the alpha (`top`'s for
  both): a fade to see-through is drawn a line at a time. Smooth corners (0.89: `smooth`,
  `smoothCorners`) are the same command with `PathSmooth`: the corner's coverage measured
  as the squircle's (|x|^4 + |y|^4, `squircleReach`, the glass material's), its points
  (`roundPath(..., smooth = true)`) on that curve, and the GPU's corner masks kept apart by it.
- **The looks are four** (`uiLook`: Classic, Glass, Gloss, and since 0.90 the flat Harmony; Matte
  went in 0.87, its names in 0.99.20 -- and a kept look or a scheme's number of before maps to
  Glass's: `keptScheme`).
  `glassLook()` is true in the three newer ones (not with a high-contrast scheme); `glossLook()`
  picks Gloss, `flatLook()` Harmony -- one color a face, no gradient, light, shadow or blur:
  its faces are the same procs' flat branch (`flatVeil`, `flatCard`, `flatInk`), and a control
  that shades or shadows a face by itself gives Harmony one color instead. Schemes are
  kept by name and number (`look.scheme`, `look.colors`): a scheme taken out never shifts the
  others for a user. A control draws its
  faces through the look's procs (`buttonFace`, `glassFace`, `glassWell`,
  `glassAccent`, `fieldFace`, `selectFill`, `titleBar`, `barFace`,
  `tintedFace`), not its own colors, so a new look reaches it.
  `tests/test_looks.nim` and `tests/test_gpu.nim` go through each look and
  its schemes (`lookSchemes`).
- **The controls from phones are `retroui/mobile`** (navBar, searchBar, the
  table rows, the wheels, quantity, pageDots, swipeRow, the sheets, the
  alert, actionBar, popover, roundButton, indexBar, messageBubble,
  clockFace, appIcon, texture, checkRow, editRow, vslider, ratingStars,
  coverFlow, slideToConfirm, bigButton). A control that changes a list
  (`editRow`) returns what was done and lets the app change its list after
  the loop that draws the rows -- it never takes the app's seq.
- **Every phone app is right on a tablet too.** On a phone its pages lie one
  over another (Back); from the medium size class up -- a tablet, a phone on
  its side, a computer -- its list sits down the left and the page chosen
  beside it, each under its own bar, the row of the page shown drawn chosen
  (`tableRow(selected = true)`), Back only past the page beside the list, and
  the phone's Back closing the app from there (Retro Music's `splitView`,
  Retro Tasks'). Its tests draw it both ways. Gloss draws them as phones did in 2012 (as
  iOS 6 drew them: gray buttons, the default one blue,
  a thin progress bar, a one-piece stepper, a popover in a dark frame, a
  black status bar) and Glass as they do now; keep each look's own (its colors, its corners, its
  text pressed in or not) when a control changes. Its sheets are modal
  as dialogs are (`ui.curDialog`, `ui.dialogTopNow`, `LayerDialog`) and put
  back the dialog they were drawn in.
- **Gloss's colors and sizes are iOS 6's, measured** (from reference
  drawings of every part; nothing of them copied in -- every part is drawn
  in code, in the kit's font, and the look is called Gloss, never by the
  phone's name, in an app). widgets.nim keeps them as stops (`navStops`,
  `steelStops`, `blueStops`...): in Gloss Light's hue, turned to a scheme's
  by `glossTint`, a face shaded through them by `glossStopsAt` or
  `glossStops`, the lines and shadows inside it by `glossInsetLines` and
  `glossTopShade`. A point size becomes a style's size by 15 to the em on a
  phone (20 points: 1.333). A part with no measured color takes
  `glossTone`. Gloss on a light window may have pinstripes
  (`glossPinstripes`, off by default): a test that reads the window's
  color under a control takes the stripe's too.
- **docs/controls.md is made whole by tools/shots.nim** (`./shots`), its
  text from the examples' and parts' words there and the doc comments of
  the code: never edit the guide by hand -- the next full make loses it.
  `SHOTS_ONLY=name ./shots` draws one example's pictures again.
- **On Android and iOS, Glass and Gloss are apps of the phone's**
  (`phoneLook`): dialogs are pages (`beginPageDialog` behind `beginDialog`;
  a `msgBox` stays an alert: `dlgAlert`), controls are finger-sized on
  tablets too (`fingers`; the metrics fitted again when `uiLook` changes),
  Appearance has the look, its colors, the sizes ("Controls", to choose the
  desktop's back) and the font only (`phoneSystem` in mobile.nim), and the
  look's own colors follow the system's light or dark (`systemColors`,
  `followSystemColors` from `appFrameDone`; an app's own theme stays; on
  a Mac too, 0.95). Secondary words are drawn in `secondaryText()` (4.5
  to 1 on window and fields in every scheme), never `Theme.gray` -- that
  is for what can't be used now; small words in `smallText(k)`; a new
  scheme is checked by `tests/test_apple.nim` (docs/apple-audit.md).
  The text starts at the system's size (`systemText`, read by `systemPrefs` on every system:
  docs/android-audit.md has the table), and the user's step larger or smaller is what
  `storeAppearance` keeps (`look.textstep`): an example never sets a fixed `setTextScale` as it
  starts, and "back to normal" means `systemText`, not 100. `systemFontOff` (the tests, the
  pictures, a program drawn without a window) keeps 100 %.
  Glass draws itself from `glassPlate` (a card's face and soft shadow) and
  `glassBlue` (the highlight lit, glowing): a sheet's glass is the scheme's
  (`sheetGlass`: smoked on a dark window, never a light card there), and a
  card is lighter than a dark window, not darker. Gloss Onyx (`glossOnyx`)
  is Gloss's third scheme, not Gloss Dark: its floating tab bar and pill
  buttons are its own. Glass's modern glass effect (`glassEffect`,
  `glassFx()`) is drawn by `glassSurface` (a blur of what is under it, a
  sheen, `glassRim`'s lit edge) and through `frostedFace`: the floating tab
  bar is drawn on the dialogs' layer over the content, takes input on the
  window's (`setLayer` round its drawing), blocks the content under it
  (`ui.blockers`) and leaves `ui.floatInset` for `endPage` and `endPanel` to
  scroll past it -- something new that floats over the content does the same.
  With the glass effect the large surfaces -- `frostedFace` (menus, sheets,
  dialogs), the menus' own glass, `endCard`, the table groups, the floating tab
  bar and search capsule (`glassSurface(..., material = true)`), a lifted row --
  are the glass material (`glassMaterial`: body, band, glow, fixed grain, rim,
  squircle corners; its still parts one cached `Bitmap` per size, accent and
  recipe, LRU of 48); the lens glass (`glassSurface` without `material`) stays
  for knobs and small buttons. Its numbers are `glassRecipeDark`/`Light`: a
  change of the look of the material is a change of those, not of new code. A
  panel whose size is known only after its contents uses `materialBehind(mark,
  r)` (`reorderSpans` puts the material under them). Controls inside
  `onMaterial`/`materialCard` (`materialDepth > 0`, `onMaterialNow()`) draw
  their tracks and faces see-through (`materialFace`) and what is on flat in the
  accent -- a new Glass control's face goes through `glassFace`/`glassWell`/
  `glassTrack`/`glassAccent`/`glassBlue` to get this for free.
  A panel down to the foot that took it sets `ui.floatTaken`: the page then
  doesn't scroll for it too (its scroll bar was always there on phones). The
  navigation bar and a search bar under it are one band of glass on the
  dialogs' layer, their buttons taking input with the window's through
  `inputAs` (not `setLayer` round each `interact`: `navButton` and the search
  box interact inside), recorded in `glassBand`; a plain panel or a
  `pageView` right under it clips up to its top (`glassBandAbove`) so what
  scrolls up shows through it. On a touch screen in the newer looks
  `scrollBarFor` and the window's page draw the thin line of `overlayBars`,
  never the 3.1 bar: a view a finger doesn't move passes `overlay = false`.
- **The system's events read during work in a frame** (`busyPump`) ask for
  the keyboard as it is (`keyboardFlags()`), never `{}`: on Android and iOS
  `{}` lets the keyboard go, and it came back the next frame -- the
  keyboard flickered while Retro Music's search filled in.
- **On Android the app draws in a surface view in the window's views**
  (`RetroActivity.pictureInView`), not the window's surface taken whole: the
  window's views draw a free window's frame. Touches (`evX`, `evY` in
  android_glue.c), the insets, the views laid over the app (`RetroWeb`,
  `RetroMedia`) and a screen reader's boxes are moved by its place in the
  window (`nativeSurfaceAt`, `RetroActivity.surfaceX/Y`); something new
  that reads a touch's place or puts a window over the app does the same.
  A touch that comes down beside the picture (`besidePicture`: a free
  window's title bar and edges) is left unhandled for the window's views --
  the native input queue sees every touch first and would keep the frame's.
  `RetroActivity.sendInsets` sends the insets as the picture's (the window's
  less what lies between the picture and its edges) after every layout; the
  picture is under the bars only filling the screen (`underBars`), between
  them in split screen and small windows.
- **A widget's id from a variable is its address** (`idOf(v)`): a local's
  address can change between frames (the sanitizers move the stack), so a
  settings row filled from a local each frame is known by its title
  (`settingToggle`, `settingCombo`).
- **The default look is Classic on computers and the web, Glass on Android
  and iOS** (`uiLook`, `ui.theme` in core.nim; Gloss before 0.95 -- Apple's
  guidance has iOS 6's gradients for a brand an app chooses, not a current
  phone's default). A phone control takes its
  colors from the scheme -- in Gloss's own schemes (`glossOwnScheme`) iOS
  6's steel blue and black, in any other the scheme's (`glossBarColors`,
  `glossDarkFace`); the status bar over the app's bars is `statusBarColor`
  (the top bar's, darker) -- and from `MobileStyle` (`mobileStyle`,
  `withMobileStyle`) before both: a new color or size a phone control draws
  goes there, alpha 0 or 0 the look's own, never a constant the app can't
  change. Keep Gloss's own schemes drawn exactly as iOS 6 (the pictures of
  docs/controls.md show it).
- **The settings rows are a phone's in a `tableGroup`** (mobile.nim:
  `settingRow` takes the group's row face): `settingCombo` there is a row
  with its value and a chevron opening a page of choices (`choicePage`, a
  dialog: a page on phones; in a dialog drawn as that dialog ends,
  `afterDialog`, so it lies over it -- dialogs share one layer, and one opened
  in the middle of another's body is under the rest of it). `appearanceSettings`
  puts its rows in groups by itself with touch sizes in Glass or Gloss.
  The touch behaviors of a page -- its ends stretched (`pullStep`, by the
  kit's own pan: `panAlong`, `panOwner`, `dragsActive`), `pullRefresh`,
  `scrollHint`, the long page's thumb (`fastScroll`), Back by a swipe
  (`pageSwipe`) -- are the kit's, for every app: keep them to a touch
  screen (`ui.touch`), never in the way of a widget that drags by itself.
  **Every clickable part of a control goes through `interact`** (a chip's
  cross, a row's button): the screen reader's press comes there, and a
  finger's press just beside a small one is moved onto it (`snapPress`:
  last frame's `ui.targets`, grown to `TouchTarget` across the side they
  are small in; a press on any of them stays). Sizes a finger moves by
  are points (`dp(TouchSlop)`), never the screen's pixels. Hover is drawn
  only for `showsHover`/`hovered` (a mouse, not a lifted finger) and in
  Glass and Gloss alone where 3.1 had none; the wheel changes a
  value only while the control has the focus.
  The keyboard a box wants goes down as input flags with `WantTextInput`
  (`keyboardFlags`: `WantNumbers`... `EnterNext`...): the surface driver
  tells the system (`uirelays_keyboard_kind`; Android's RetroInput and
  RetroActivity.keyboardKind, iOS's UrView traits); a new kind is a flag,
  a number in both and a case in each.
- **Retro Music uses the services' own ways only**: Spotify's Web API and
  Spotify Connect (the user's own developer app; Spotify's apps play),
  the YouTube Data API (signed in with Google through the app's own Desktop
  client given when it is built -- `RETRO_MUSIC_GOOGLE_ID`/`_SECRET`, else
  Retro Mail's, examples/music/appids.nim -- or the user's own, `youtube.readonly`)
  and YouTube's embedded player
  (the IFrame Player API, its page from the app's address -- `webPageBase`,
  the package on Android -- and on the screen while it plays: paused away
  from it), LrcLib. The free sources are read through their public APIs:
  Piped's and Invidious' search and playlist answers for YouTube Music --
  what is found still plays in YouTube's own player, never a stream from
  Piped or Invidious --, Radio Browser (the stations' own streams), Audius'
  API (its own stream address, with the app's name), the Internet
  Archive's search, metadata and downloads, and the Subsonic API of the
  user's own server (the password's salted hash, never the password). TV is
  the Free-TV list (github.com/Free-TV/IPTV), fetched when TV is opened and
  never kept in the app or the repository, the channels' own streams played
  by the system's player (`videoView`); a channel's logo is fetched as it
  shows, never bundled.
  Never a re-implementation of a service's protocol, a stream pulled from
  private endpoints, audio taken from YouTube's player, or anything that
  gets around copy protection.
- **A graph's layout without a window is `retroui/forcelayout`**; the
  control (`graphView`) is `retroui/forcegraph`, which imports the UI. A
  module that draws nothing on screen (`retroui/board`) imports the
  layout alone.
- **Nim 2.4 refuses a loop variable kept by a nested proc**
  (`for (kind, title) in [...]: grid(..., proc () = use(kind))`: "'kind'
  is of type <lent string> which cannot be captured"). Give the loop a
  copy as its first line (`let kind = kind`). Only a real build says so,
  not `nim check`, so the warning check misses it:
  `python3 tools/lentfix.py FILE.nim` with Nim 2.4 finds and fixes them.
- **Nim 2.4 (2.4.2 and 2.4.4) reads `s[^1]` after `s.add` moved it** (`s.add s[^1] + x`:
  docs/nim-bugs.md): take the value into a `let`, then add it;
  `python3 tools/addcheck.py` finds every one and must say 0.
- **Nim 2.4 (2.4.2 and 2.4.4) leaks a string of a literal array in a `for` whose runes it
  reads** (`for s in ["a", "b"]: for r in s.runes`, or
  `for c in s.toOpenArray(...)`: a copy of each, every time --
  docs/nim-bugs.md 8): put the list in a `let` or a `const` first. The
  kit's code has none; the nightly's sanitizers find a test's.
- **Two 16-bit numbers multiplied in C are signed ints first** (C's own
  promotion): `uint16 * uint16` that can pass 2^31 is undefined -- a
  32-bit program's UBSan and WebAssembly find it. Multiply in `uint32`
  and keep the bits wanted (`t1Decrypt`).
- **A change to the kit's C headers** (`simdkit.h` and the others) is not
  seen by Nim's cache: the C it made from a module stays, built with the
  old header. Measure or test such a change from a fresh `--nimcache`
  (or `XDG_CACHE_HOME`); `tools/bench.py` and the suite's clean clone do.
- **Waiting on the thread that draws** (a process, a download, another
  thread): tick the busy box as it waits (`busyTick()` every few tens of
  ms) and stop at its Cancel (`busyCancelAsked`) -- a `sleep` loop alone
  is a window that does not answer (Windows' hang report, Android's "not
  responding"). `downloadFile` does so; a blocking call into the system
  (Android's Java part) is made from a thread of its own meanwhile.
- **Windows' functions with `winapi`, never `dynlib`** (0.96.1, issue
  #11): `proc GetKeyState(k: int32): int16 {.stdcall, winapi: "user32",
  importc.}` (`uirelays/drivers/winimport`) puts it in the program's import
  table; `dynlib` looks it up by name as the program starts -- a nearly
  empty import table and Windows' names as text, a loader's shape, which
  antivirus programs called Cobalt Strike. `dynlib` stays for a DLL without
  an import library in MinGW (`combase`'s WinRT), and a function only newer
  Windows has is looked up where it is used (LoadLibrary, GetProcAddress).
  No SuspendThread, GetThreadContext, ReadProcessMemory, GetAsyncKeyState,
  SetWindowsHookEx in what every app has (`hangwatch`'s stack reading is
  `-d:retroHangStacks`), and nothing appended after a program's end.
  `tests/test_winimports.nim` and `tools/winimports.py --check` (the CI's
  and the release's Windows builds) hold it.
- **Speed is measured, not guessed** (0.97): a change to drawing, layout, text or the frame loop
  is run against the commit before it -- `python3 tools/bench.py --compare HEAD~1 --check` --
  and the Performance workflow (`.github/workflows/perf.yml`) holds every push to it on Linux,
  Windows, macOS, Android and Chromium: a scene more than 10% slower, bigger or allocating fails
  it, and a window at rest on Linux over 20 MB (`BUDGET_REST_KB`). A new scene goes in
  `tools/bench.nim`'s `AllScenes` and `tools/bench.py`'s `SCENES` and `NAMES`. "Faster than
  native" is written only where `tools/benchnative.py`'s numbers show it.
- **A frame that only draws allocates nothing** (0.97, `tests/test_noalloc.nim`, built with
  `-d:nimAllocStats`): no string made per frame for a key (`pushId(int)` hashes the digits; a
  literal key), no closure made per call (a template), no `getOrDefault` copy of an object with
  seqs (`mgetOrPut`, or `mpairs` -- `pairs` over a table of objects copies each value),
  buffers kept and swapped, caches that keep the most recently used (`retroui/lru`) instead of
  tables emptied when full. Find an allocation's place with a wrapped `malloc` and `backtrace`.
  0.99.5 (the bench's list, dashboard, document, type, phone, springs and spinner at 0 a frame,
  on the CPU and the GPU): an id of a number and a string is `fnv(n, h)` / `idOfLabel` /
  `fnv(s, static(fnv("kind:")))`, never `"kind:" & $n`; an `if` that gives a string param or
  global copies it (`let t = if c: f(s) else: s`, an argument too) -- branch around the call; a
  nested proc that captures a local makes its closure each time the proc runs, whether or not
  it is called (a template, or a top-level proc); a fixed set of points or stops is an array,
  not a seq; a cache that is full writes the new entry into the room of the one it lets go of
  (`lru.slot`, the glyph cache's `renderInto`, `wrapInto`'s line buffers); a text cut short is
  drawn with `textEllipsized` (`ellipsize` copies even what fits); a per-frame proc that only
  matters on a key (`hotkeyPressed`) looks at the key first; what is polled every few seconds
  (the desktop's settings, the memory) reads into a kept buffer or looks at a file's time
  first. To find one: build `tools/bench.nim` with `-d:release -d:useMalloc -d:nimAllocStats
  --debugger:native` (`--opt:none` for exact lines), break on `_ZN6system13getAllocStatsE`,
  then on `malloc`, `calloc`, `realloc` with `bt 14` and `continue`, and count the first kit
  frame of each. 0.99.15: an app's frames at rest are counted the same way -- built with
  `-d:nimAllocStats`, the profiler's "allocations" a frame and `RETRO_STRICT=1` (a frame that
  changed nothing and made some, said once a second); `RETRO_SCRIPT="wait:1;frames:120;quit"`
  runs frames with nothing changed; Valgrind's DHAT on two runs of different lengths (`frames:100`
  and `frames:300`) gives each place's count a frame. What a script or a screen reader listens to
  (the access tree) is made each frame then; nothing else of the kit's. A string id of a kind
  and a key is `idOfLabel(kind, key)` / `pushIdOf(kind, key)`; a `let` of a proc's `lent` result
  copies it (read the field in place: a template).
- **No cycles, ready for Nim 3** (0.99.15, docs/nim3.md): `test_noalloc` built with
  `-d:nimOrcStats` frees no cyclic object in any scene; the nightly's "memory" job runs tests
  under `--mm:atomicArc` (Nim 3's only model) and under `--mm:arc` with Valgrind (a cycle would be
  lost), and two apps' smoke runs under Valgrind; its "nimony" job (allowed to fail) runs `nimony
  c` on the pure modules. New kit code: no macro, no `method`, nil said in one place, raises
  marked, a type that can reach itself broken with an id or `{.cursor.}`.
- **Twenty-nine examples at rest allocate nothing** (0.99.52: Now Playing gone to its own repository; 0.99.16, 0.99.17, 0.99.19, 0.99.20, 0.99.21, 0.99.22, 0.99.31): `tools/restallocs.sh`
  (in CI) builds hello, notepad, sevenguis, bmi, skinned, invoice, ledger, charts, androidapis,
  mail, native, podcast, communicator, tasks, grow, music, site, retrodns, gallery, higdesk,
  higphone, starcatch, dial, reel (0.99.31), dhakira, retroboard, photo (`photo~20`: settled 20 seconds,
  its start looks through the system's fonts), filemanager and taskman (0.99.22) with
  `-d:nimAllocStats` and fails when 120 frames at rest (`RETRO_SCRIPT`'s `frames:120`, which says
  its count, the tree for screen readers not made) made one; `NAME@CONTROL` counts the page that
  clicking CONTROL opens. A number or a date written each frame goes in place (`addNumber`,
  `addDate`, `grid`'s `into`); text cut to fit each frame is `ellipsizeKept`; a name for a screen
  reader is `accessName`'s, made only while one is on. A string a frame drawn from
  the app's state is kept until the state changes (`(n: int, text: string)` beside it); a label of
  several lines, a chart's axis, a material label's capitals, `drawFacts`' facts are kept by the
  kit in an `Lru` keyed by the text's hash (the text kept beside, compared) -- and by the text's
  style when the layout depends on it. A pointer into an `Lru` holds until its next `slot`: keep
  both, then look both up. Never return the address of a `string` parameter (it is a copy: the
  pointer dangles). An `if` whose branches are strings copies -- pass the one chosen (`ptr`, a
  template, two calls). `for i, x in seq` copies `x` (`pairs`); `for x in seq` does not. A closure
  in a widget proc makes its room each call: a template, or a `{.nimcall.}` proc with a module
  `var` for what it reads (`grid(data)`, `fileList`) -- the room is made at the proc's start
  whatever branch runs, so a closure used in one branch goes in a proc of its own
  (`settingCombo`'s `choiceLater`, `fileList`'s `iconItems`, `groupedItems`). `var a, b
  {.global.}: T` makes only `b` global: one `{.global.}` var a line. A `const` of seqs is copied
  where it is read (Nim 2.2): a `let`, read by index. A whole app at rest: `tests/test_noalloc.nim`
  draws every page of examples/tasks, a phone's and a tablet's.
- **What 0.99.19 taught** (keep to it):
  - A value a proc keeps and gives each frame -- a pixel icon, the device's name -- is returned
    `lent` (`proc pixelIcon*(...): lent Icon`): returned as a copy, each frame allocated it. One
    computed in an `if` with another branch is a copy too (`label(if n.len > 0: n else: "-")`):
    two calls, each with its own.
  - What is made only to compare with the last frame's (`title & "\n" & text`) costs what it
    saves: keep the parts it is made of, compare them, make it when they changed.
  - An app's frame does no work for a page it does not show: a closure literal anywhere in the
    app's block makes the block's room every frame (Android APIs' drag source), a dialog's title
    made before `if shown`, a query of the store with nothing found asked again each frame.
  - A poller never takes itself out of `idlePollers` while the kit goes through them: a frame
    hook does it (the length changed while iterating).
  - GTK's events made for an off-screen window (GtkOffscreenWindow) are sent inside X's error
    trap (`gdk_x11_display_error_trap_push`): GTK asks X where the pointer is over a window X does
    not have, and X's error ends the program.
  - A workflow's step name with ": " in it is quoted: unquoted, the file is no YAML and GitHub runs
    none of its jobs, saying only that a run of no jobs failed (CI reads them all first now).
  - Android's WebViewClient answers `onRenderProcessGone` (true, the page let go): unanswered, the
    renderer's crash stops the whole app. The emulator's WebView crashed so; a phone's does when
    memory is short.
  - An accessibility event is sent only while `AccessibilityManager.isEnabled()`, and its throw
    caught: a reader of the window letting go (uiautomator, TalkBack switched off) between the
    check and the send makes Android throw, and the app stops.
  - A check in a CI script that drives a device (adb) is bounded (`timeout`): one that hangs takes
    the job's whole time and every check after it.
- **What 0.99.20 taught** (keep to it):
  - A text made from what does not change each frame goes through `keptText(key, body)` (one
    expression: the kept text given as it is, `lent`; a `block:` that gave it copied it each call).
    Its key is a hash: several parts `hash(a) !& hash(b)`, never a tuple holding texts (the tuple
    copies them). Key by what the text is made of; something unbounded (a page's every title)
    goes in a variable of its own made when it changed.
  - A table's entry read for one field or changed in place is looked up where it is
    (`withValue`, `template m: untyped = table[key]`): `getOrDefault` and `var m = t[key] ...
    t[key] = m` copy all it holds, its lists too, each frame (memos, MDI areas, `later`).
  - A list filtered each frame is filtered in place (`list[j] = list[i]`, `setLen`), a list made
    each frame is a `{.global.}` written into after `setLen(0)`; a proc keeps a returned list
    `lent` when callers only read it (`placeList`).
  - A menu's or a sheet's items are made while it is open and kept while it closes; a tool bar's
    overflow writes its key into a kept slot.
  - A `const` object of lists given by a proc is copied at each call (Vulkan's shader blocks): a
    `let` array of them, read by index.
  - The allocation tracer keeps the main thread only (WebKit's and the drivers' threads allocate
    too) and builds with `--opt:none` for exact lines; a line inside a template names the
    template's.
- **What 0.99.21 taught** (keep to it):
  - A loop over a container reached through a template that looks up a table (`for k in
    m.rects.keys` with `template m: untyped = mdis[key]`) copies the container at each loop: take
    the entry's address once (`let mp = addr mdis[key]; template m: untyped = mp[]`).
  - `let x = aProcGivingLent()` copies when Nim cannot prove nothing changes the source while `x`
    lives (the app's frame changes everything): `let x {.cursor.} = ...` reads it in place
    (`webView`'s event).
  - A proc with a closure makes the closure's room at its start, every call, also when it returns
    at once: a dialog with closures is two procs -- the check of whether it is open, and its body
    (`exportDialog` / `exportDialogNow`) -- or its closures in small procs of their own taking what
    they read (`stepMove(d, ls, dx, dy)`). Atelier had some thirty so, each a frame at rest.
  - A list given to a call each frame is made when what it is made of changes (`presetAsked`,
    `exportPattern`), or is a `const` read through `toOpenArray`; `@[...]` in a call is a new seq
    each frame, `"*" & ext` a new string.
  - A font's bytes are a `FontBytes`, shared by everything that reads them (the faces, the layout,
    the PDF writer), and a TrueType file on the disk is mapped, not read (`fontFileBytes`).
  - A small picture on the GPU goes on a page shared with others (`pageTile`, a pixel of its edge
    around it) -- one texture bound for many; a picture changed more than three times gets its own
    (a page written while the GPU draws from it may be copied whole). Pages are 512 pixels: 1024
    held more and cost the gallery 3 MB.
  - A saving that compares (a canvas's rows) costs what it saves when everything changes: compare
    while the changes are small, and stop for a while when they are not (`wholeFor`). Measure the
    bench's scenes against the last release before keeping such a change (`tools/bench.py
    --compare v0.99.20`): Lottie got 10 % slower on the GPU until then.
  - Numbers of what the GPU was given (`gpuTally`) are counted in the renderer, not the backend: the
    six backends count alike.
  - The tracer needs the app to run past the time it waits (`MT_FRAMES`): frames at rest are
    quick, and 4000 of them end before it starts.
- **What 0.99.28 taught** (keep to it):
  - Holding input for a late start is lag unless something holds the frames to the refresh: on
    Xvfb (frames shown as soon as they are made) it made a drag's newest input 8 ms where it was
    5.2. Android's frames are always held (BufferQueue, Choreographer), so the late start is the
    glue's (`uirelays_late_start`, `uirelays_late_target`) and not the desktop's. Measure a lag
    change by each frame's newest input too (`newestInputStats`), not only its first: a frame
    begun late takes in more input, so its first input waits longer by design.
  - A frame's own work is its time less its wait on the screen (`screenWaitMs`: the frame before
    done, a swap that blocks); a cost that counts the wait leads the late start to begin too early.
  - Android's touches as they come: the activity's `requestUnbufferedDispatch` (Android 11 on, by
    reflection: RetroActivity's "unbufferedTouch"); Java changed means `sh tools/android/build_dex.sh`
    (android.jar 33 or later, dalvik-exchange) and androiddex.nim committed with it.
  - Android's performance hints (APerformanceHint) and the thread's priority: in the glue, looked up
    by dlsym, nothing on older Androids; told only frames that moved, their target the refresh.
  - A present mode of a device extension (FIFO_LATEST_READY) wants the extension and its feature
    in the device's pNext chain beside the others (the YCbCr one): keep the chain whole on the
    fallback that drops the hardware buffers. Extension names to `devExts` as string literals,
    never a loop's copy (a dangling cstring by vkCreateDevice).
  - Tearing is a game's choice, never the default: `setTearing` reaches Vulkan (IMMEDIATE), OpenGL
    (swap interval 0) and Wayland (tearing control) only when asked.
- **What 0.99.29 taught** (keep to it):
  - Read what the kit already does before saying it does not: the app's pause already told its
    caches to keep little (memwatch's `watchTick`); the gap was a warning that came while the loop
    waited in the background, seen only when the app came back -- a warning wakes the loop now.
  - A frame numbered by the system is noted once (`glassLastId`): a driver that put nothing new on
    the screen gives the last number again, and counting it again gave a wrong time to the glass.
  - A lost Vulkan device is not started again as it was: the kit's three tries all failed on it.
    What was made on it is forgotten (`vdForgetDevice`: every module-level handle back to its
    first value), the window's swapchain and surface destroyed first (a window has one
    swapchain), and the next start makes a new instance and device. Test it with
    `vulkanLoseDeviceAt` (test_vklost), under the validation layer too.
  - A flag the work's threads ask at once is read and set atomically (`RUK_GET`, `RUK_SET` in
    simdkit.h): ThreadSanitizer found the AVX2 flag set by one thread as another read it. Run it
    on the threaded tests (the nightly's "threads" job); GStreamer's and GLib's own reports are
    theirs (libraries not built for it), and a thread never joined is not a race
    (`report_thread_leaks=0`). Rebuild with `-f` after a C header changes: Nim does not see a
    header a `{.compile.}`d file includes, and the old object was tested.
  - std/times's local time (`local`, `now`) is C's `localtime` on POSIX, one buffer for every
    thread: take it under a lock where the work's threads ask for it (`retroui/zip`'s
    `localLock`; docs/nim-bugs.md 10).
  - A watch that writes where a thread is (Android's not answering, crashlog.c) signals that thread
    (SIGURG, ignored where not caught) with SA_RESTART, so a call it was blocked in goes on.
  - A report says what the system says, not what the kit supposes: "from the cache" was the cache
    file's being there; each Vulkan pipeline now says whether the cache had it (creation feedback).
  - No question to Java (a binder call: 2 to 3 ms on a Maleoon) for an answer nothing will use:
    `Downloads.tick` asks the network only while an item waits or runs; and an answer the system
    can push (a network callback) is kept from it, not asked of its service each time.
  - The profiler divides a container's stretch at every control, a node or not (`markAdd`): a
    control that takes no press now made no node, and a row's 12 ms said nothing of where.
  - In an immediate-mode kit a scrolled view's content past its edges is never drawn: shifting it at
    the last moment ("late latching") needs every scrolling control to draw a margin into a layer
    of its own on every GPU API -- not done; the finger's lead to the system's planned glass time
    covers the same lag.
  - A GitHub step with no `shell:` runs `bash -e`, without pipefail: a test piped into `tee`
    passes the step whatever it did. Put `set -o pipefail` first in such a step; CI's Vulkan step
    hid two tests failing under `RETRO_TEST_GPU_API=vulkan` from 0.99.24 (a cache file's name
    changed, an OpenGL check run on Vulkan). Run a CI step here as CI runs it, its exit read.
- **What 0.99.30 taught** (keep to it):
  - Grep for a feature before proposing it: Vulkan's pipelines were made on every core since
    0.99.18 and Android's glass times came in 0.99.26 -- two of the release's eleven ideas were in.
    Read the code under a comment too: the page's "every sample the browser kept" handed over one.
  - Windows without Windows: a test built with MinGW (`-d:mingw --os:windows
    --gcc.exe:x86_64-w64-mingw32-gcc --gcc.linkerexe:x86_64-w64-mingw32-gcc`) runs under Wine here.
    What fails there for the test's own reasons (a Linux path, Python or Nim wanted at run time, the
    system's own Recycle Bin, a file Windows keeps open) stays out of CI's Windows list; what fails
    for the kit's is a bug.
  - pipefail where a result flows into `tee`, not on every step: `ccache -s | head` and a lookup
    through `grep | head` end their left side early, and would fail the step.
  - A clock converted is the clock Nim reads: Windows' MonoTime is the counter times 10^9 div its
    frequency, whole numbers (not a float's); Apple's presented time is converted through
    Core Animation's now, not assumed to be Nim's.
  - A lesson whose output is numbers that change each run is `#> build-only`: no picture made of
    it differs every time it is made.
- **What 0.99.31 taught** (keep to it):
  - Read every failed job of the last runs before a release, not only the job asked about:
    Performance had not passed from 0.99.23 to 0.99.30 and nobody read why -- Windows' bench gave nothing at all,
    the soak's floor swung, the slowest frames moved by one beat of the screen. A check that fails
    every run is a check nobody believes; fix it or the kit.
  - A bound for each wait in a CI script: a run's numbers taken as they are printed, a process
    still going after them stopped and said; an emulator asked if it still answers after each
    check. A frozen device must end the job in minutes with one line, not at the job's limit.
  - What reaches an Android app from `am start --es` is what its activity copies: RETRO_ settings
    alone. A check's switch of its own is named RETRO_ too, or it never arrives.
  - Bytes a system keeps reading (Direct3D 12's pipeline library, a mapped file, a buffer an API
    reads later) are the C side's, kept as long as what reads them -- never a Nim string's, freed
    as the call returns.
  - Memory that swings between levels is not a leak: a leak lifts the floor and the ceiling both.
    An allocation count is every thread's: count frames, not seconds, and the frames that changed
    nothing.
  - A worker still running as the program ends reads freed globals: let the background go quiet
    (`backgroundQuiet`) in the end hooks; a test's clock moved by one thread and read by others
    is atomic.
  - Something deprecated goes in the next release that removes things: in `docs/api-breaks.txt`
    with what to write, a call to it an `{.error.}` that says so as it builds.
  - A finger is not a mouse: what a control does under a finger -- the slop, the page's pan, a
    long press -- is checked with a finger's events (a harness's with `ui.touch`, a script's drag
    with RETRO_TOUCH=1), never only with the mouse's. A control of the kit's or yours that is
    dragged asks `interact(..., drags = true)`.
  - A new drawing command (`drawBitmapMesh`) goes through every place a command kind is read: its
    recording and replay, the mirrored frame, a scrolled view's note, the CPU's bands, the GPU's
    command and its textures kept -- and a test of the CPU's pixels against each GPU API's
    (OpenGL and Vulkan here, Direct3D 12 and 11 under Wine).
- **What 0.99.40 taught** (keep to it):
  - An at-rest check runs with the pointer where a person leaves it: over the window, still. The
    Windows runner's pointer lay over the benchmark's window and a `memo` ran every frame "because
    the mouse is over it"; Linux's Xvfb pointer lay outside. Under Wine, move it there
    (`xdotool mousemove`) after the window opens. Kept work is replayed while nothing about the
    pointer changed -- the same place, nothing pressed -- with what it gave the frame (the
    control lit, the tooltip, the pointer's shape).
  - A release's diff is read file by file for a file it emptied: 0.99.37 committed the skill's
    references/looks.md empty and three releases passed every check -- a reference SKILL.md
    points at is checked to be there and not empty.
  - A picture compared between runs is made in the same number of frames, not the same time: a
    busy machine drew fewer frames, and every spinner's phase moved.
  - A check makes the room it looks at on every screen: B6's "no room under the pages" was a note,
    and the check passed a release without looking. A check that fails on a device says what the
    device saw, so the next run shows why.
  - A shared picture is counted once wherever memory is summed (`layerBytes(L, seen)`).
  - An event the kit makes for a system view is made whole, as the system's would be: its source
    and its pointer's tool (a finger's), not the short `MotionEvent.obtain`, whose pointer is of no
    known tool. (0.99.40 thought it was why Android 11's and 15's WebViews typed nothing; 0.99.41
    found the tap missed the field -- see there.)
  - A check run on the emulator never waits without a limit on adb: `adb logcat` waits for a
    device that is gone (90 minutes, the job cancelled).
  - "None carried" is a state every font path handles: a face the program does not carry reads
    nothing at start (its lines from a table), stands in for the font given, and draws nothing
    -- no raise -- before one is given. A new `FaceId` range goes through every array and range
    of faces (`fontMemory`, `fontsHeld`, the report's bold set: `isBold`, not a list).
  - A letter looked for in the system is asked once and its file kept open for the rest of its
    script; a family that gives its place lets go of its glyphs (`facesChanged`: the masks' key
    has `fontGen`). Checked with fonts of one letter each (`emptyTtf(letters)`), not the
    machine's fonts.
  - A call an app polls each frame (a launcher's `packagesChanged`, `homePressed`) asks Java only
    when Java said something came (`askJava`; `RetroActivity.posted()` from the Java side), and
    a list it returns is `lent`, not copied.
  - `inert` takes the frame's typed text away while it draws: what a focused box inside it would
    have taken is held as the block ends (`holdTyped`), not looked for inside it.
  - A widget's id is never the address of a copy made for it (`var x = float(v[i])` and
    `idOf(x)`): the sanitizers' build moves locals from frame to frame (dragNumbers' click went to
    another field; schemeEditor's Dark box, the color dialogs' Opacity). The id of what it
    edits -- `idOf(v[i])`, `checkbox(..., s.dark)` --, or a field of the dialog's own state.
  - A channel a thread writes is freed when the thread is joined, not left to the end: the
    sanitizers call it lost once the thread ends first (stopLanguageServer).
  - A loop's bounds read from a seq the loop adds to are read before it (`let (a, b) = ...`):
    a `for r in x[u].rank ..< x[v].rank` reads `b` in place each turn, freed once `x` grows.
  - A length read from a file is capped so that two added never overflow (psd's `u64` as its
    `u32`): a place plus a length past 2^62 is an OverflowDefect, not a refusal.
  - A CI cache is kept by a step of its own (`actions/cache/save`, `if: always()`) right after
    the work it speeds up: `actions/cache` keeps it only when the whole job passes, and a job that
    fails once builds everything anew from then on -- slower, then out of time.
- **What 0.99.63 taught** (keep to it):
  - **The screen's rate is asked, never taken for 60**: `quickTurn` (core.nim) is what `wakeIn(16)` waits on a computer. A new driver gives `windowRelays.refreshRate` (0 where it
    does not know, and before its window or its connection is there: X11's crashed when asked too early). `$RETRO_SCREEN_HZ` tries it.
  - **What moves goes by `ui.nowFine`**, in `float`s: whole milliseconds are a seventh of a 144 Hz frame. A test's clock (the harness's ticks) is given back as it is.
  - **The target for scrolling is held by `tools/bench.py --scroll --check`** (perf.yml): the drawing thread's own processor time, so it says the same on a runner with no graphics card.
    A scene that scrolls goes into `SCROLL_SCENES`. Frames a second on lavapipe say nothing of a real card, and are told, not judged.
  - **A thread the system made has no Nim heap** (GStreamer's, MediaCodec's, VideoToolbox's, Media Foundation's callbacks): what it allocates is `c_malloc`'s, what it touches is not a
    `ref`, a `seq` or a `string`; `allocShared` crashed there.
  - **A decoder is asked for nothing before its first key picture**, is let wait longer for the first picture than for the others (an emulator's takes seconds), and gives its own times back:
    match pictures to packets by those you gave, by order where they are not yours.
  - **A page's own rules refuse a blob's script** (CSP): an AudioWorklet's processor is in retro.js itself, which the worklet loads by its own address. `rt.mem` in a page is a `WebAssembly.Memory`: views are on `.buffer`, made anew
    after it grew.
  - **Two of one thing are told apart by their owner** (`addr open`), not by what they say: two pickers with no title shared a key.
  - What comes from a thread of the system's -- a file picked, a picture decoded -- wakes the loop itself (`interruptWaitEvent`, `wakeNow`): an app must not poll for it.
  - A permission that is not in the manifest cannot be granted: ask the package (`storageDeclared`) before showing a button for it.
  - **An Android window goes to one drawer alone.** `ANativeWindow_lock` takes it for the processor for good; EGL and Vulkan are refused on it then. Nothing of the processor's is shown there while the GPU
    is wanted and may come (`cpuTakesWindow`, `gpuComing`); `freshWindow` makes it anew. No graphics start without a window (`windowAway`). `tests/test_windowowner.nim`, `tests/android/gpucheck.sh`.
  - What came back to what it was is looked at on the device: the script's `gpulost` ended as soon as a frame was drawn, by the processor too, and said nothing of the GPU that never came.
  - **`int` has 32 bits in a web page and on an old phone**: seconds since 1899, bytes of a big file, 0xC0000002 do not fit. `int(x * 86400)` read a date of 2018 as one of 1882.
    `sh tests/run32.sh test_xlsx` (gcc-multilib) for what counts days, bytes or flags, before the release, not after it.
  - **A phone's keyboard holds the word being written** (`ui.composing`): it is on the screen and not in the app's text. What tells of a box -- a reader, a search, a count -- asks for
    both (`withWord`, `accessWordToo`), and a key that moves the caret settles it first (`takeEvent`). Try typing with `TextEditingEvent`, not with `typeText` alone.
  - **Raise in an `except` branch itself**, not through a proc that does: Nim 2.4.4 keeps the exception caught there for ever (docs/nim-bugs.md, 17). A thread's loop of the kit's calls `letGoOfCaught()` after each job.
  - The nightly is read the morning after a release, each red job in its own log, before the next one is made: 0.99.62's held seven faults.
  - Looking on from the next bit, each time from the start, is quadratic: a search goes through its bytes once (`toMark` in faxcodec.nim).
  - Android 11's `input tap` names no finger: some of the system's lists leave such a touch alone. `adb emu event mouse X Y 0 1` is a finger, in an emulator.
  - Work with the app away needs three things, not one: a service, a wake lock and a Wi-Fi lock (`RetroWork.stayAwake`). Each is let go of with the last work.
- **What 0.99.62 taught** (keep to it):
  - **A look is gone over whole, by eye, with every control on one sheet**: light and dark, desktop and finger, right to left, each look beside the others. What
    a list of reports never said was there at once: a 1995 balloon in Windows 11's look, sixteen-color icons in the web's. What only Classic draws (`box`, `fill` with
    `th.face`, `raised`, `sunken`, `arrow`) stands behind `if glassLook(): ... else:`; `tests/test_looks62.nim` holds what was found.
  - `th.gray` is for what cannot be used. Quiet words are `secondaryText()`, or `rowMuted(ink, gray, face)` where the scheme's own gray reads.
  - A picture on a face of its own color has that face's ink (`dressed` does it for a button, `accentInk()`).
  - **A pan or a pinch has an owner**: a control that reads `ui.panX`, `ui.panY` or `ui.pinch` asks `panIn(r)`, `pinchIn(r)` first. A card over it takes them.
  - **What plays or listens ends before the program's memory does**: a system's thread goes on calling while `exit` takes the C libraries down.
    `addExitProc` closes it (`endStreams` in soundstream.nim); a software Vulkan's pictures go before the window (`endGpu`).
  - **Android lets go of the reader's place when the place it has is told again** (ViewRootImpl): `ACTION_ACCESSIBILITY_FOCUS` on what has it already answers
    false and sends nothing. What a reader does twice in a row is tried twice in a row.
  - An event to a screen reader carries the text of what changed: TalkBack reads it before the state.
  - **What a program asks of a computer is read from the program** (`elfneeds`), not from the computer that built it: a runner's new system is not the
    user's. Each release says for which.
  - A step that tries something on an app (`lowmemory`, `size`) ends when the app has drawn after it, never after a time; fails with what it waited for.
  - In `frame`-driven tests no wake-up of the driver's own may look like the app's: `MovingMs` is later than any animation's.
  - An emulator's reader (`app_process`) hears no plain `kill`: `pkill -9 -x app_process`, or Android keeps its place for it and the next one ends at once.
  - **An answer given in pieces keeps its status when it is cut**, on every system, and says so in `error`; one kept whole is none. All bodies go
    through `takeBody` in http.nim: a limit, a stop or a count goes there, not into six systems' loops.
  - **Each asker holds the process for itself** (`stayAlive`'s bits; RetroPlayback's holders by name): with one switch for all, the first that stopped
    ended the others' work. A service is stopped only after its `startForeground`, or Android ends the app.
- **What 0.99.61 taught** (keep to it):
  - **Yes is not done.** Android's `showSoftInput` says true and drops the keyboard when the keyboard app is being changed just then ("Ignoring onBind"
    in its log). What is asked of the system is looked for afterwards (`RetroInput.look`), asked again a few times, then left.
  - **A test that fails now and then on GitHub alone is read in its own log first** (`gh api repos/foxoman/retroui/actions/jobs/ID/logs`): what the system
    wrote there names the cause, and running the test again does not.
  - A setting of an engine's view is kept and sent when the view is made, sent again only when it changes. `webUserAgent` in every frame loaded the page in
    every frame.
  - **`webRead` has no disguise.** The kit gives a reader with nobody at the screen a name of its own (`agent`), never a person's browser's, and no brand's
    name (Chromium's web view says Chromium). `webDesktopMode` is for the person who looks at the page.
  - What is drawn into a texture smaller than the window goes part by part (`drawTile`), each part's corner on the pattern's grid (`2 * pxScale`: 3.1's dots
    count from the window's corner); what reads round itself -- a blur, a mask -- is drawn whole aside. The OpenGL programs are told the target's size
    (`glSayScale`), not the frame's. A new kind of drawing that reads the pixels round it goes into `gpuDrawnInto`'s list.
  - **What moves a shape moves all of it**: `quad` moved a shape by a fraction of a pixel and left where its shades begin (`y0`, `y1`) behind.
  - One object without the mark takes the landings (BTI) from the whole library: assembly and C built apart take `-mbranch-protection=standard`
    (`BP` in `tools/android/mksysroot.sh`). `landingsMarked` reads it, `tests/test_apkclang.nim` holds it. To try it with no such phone:
    `qemu-aarch64 -cpu max`, a program linked `-z force-bti`.
  - A hot loop with a small array on its stack pays for the stack protector at each call: the rare case that needs the array goes in a proc of its own
    (`longCode` in codec.nim), and the loop is faster for it.
  - `startThread` in what draws, plays or takes input says `wait = false`.
  - **An uncaught exception leaves Nim in its error mode**: exit procs run in it do half of what they say. `uirelays/exits` ends the mode; a program that
    takes a driver without `services` imports it. `dataDir("")` is an app's own folder on a phone alone: `ownDataDir()` everywhere.
  - A check that compares two moments (the card's picture, then the processor's) takes the first once more after the second: what came from a thread
    between them is no fault.
  - A screen reader is told a change, not the state: what was there (`beforeText`), where it changed, how long. Runes are the kit's, UTF-16 is Java's:
    `charsOf` between them.
- **What 0.99.60 taught** (keep to it):
  - **A fault hidden for long is one of a kind nothing looks for.** Mending the one is half of it: write what finds its kind over the whole kit.
    `tests/test_scenes.nim` (random pictures: part == whole, card == processor, right to left == the mirror), `SHOTS_PARTS`, `SHOTS_BOTH` and
    `SHOTS_SCHEMES` of tools/shots.nim (every example so), `tests/test_cmdhash.nim` (every field of every command). A new kind of command goes into
    the first (`Kind`) and the last; a new control has them all by its example in tools/shots.nim.
  - **No place is turned by hand.** The frame is mirrored whole (`mirrorW`), and `ui.mx` with it: `if ui.rtl: x = r.x + r.w - ...` turns it twice.
    Left to do: `wayKey()` for arrow keys, `inWay(glyph)` for an arrow that is a letter, `beginKeepSides`/`unmirrored` for what is read from its left
    everywhere. What goes out of the kit in the screen's own places (`deviceRect`, `nodeRect`, the port, the input method's caret) goes through `onScreenRect`.
  - **Numbers go into a command's hash by `mix`, one after another**, or each in bits of its own: xor-ed or multiplied together, a shape and its mirror
    image, or two values that change by the same, are the same frame, and the change is not drawn.
  - **A pixel is between four of the picture's, each brought in by itself** at the edge (`iu`, `iu1`), its color weighed by alpha where they differ
    (`mixFour`): the processor and the card alike. A picture drawn smaller is smooth by both. `simdkit.h`'s four-at-a-time form and Nim's give the same
    pixel to the bit: numbers under 2^24, a float's division rounded down.
  - What a card keeps for the kit is deleted by `glStop` and its fellows, all of it: a window may go from card to processor and back a hundred times.
  - A color in a control is the scheme's: `badColor()` for words (in `readsHere`), `schemeOr(th.bad, own)` for a red of the control's own,
    `badgeColor()` and `badgeInk()` for a count. `SHOTS_SCHEMES` shows what is not.
  - `retroui/anyapi`: D-Bus types come from the service's own introspection; a message off the bus is never trusted (`tests/test_anyapi.nim` reads 60,000
    broken ones). COM by name (`IDispatch`) runs in Wine, with `env -i`: a shell's whole environment made Wine 9 end at its start. In a page a path is walked,
    never evaluated. A Java listener is a proxy of interfaces: a class (`BroadcastReceiver`, `NetworkCallback`) needs Java.
  - **Nim lets go of a module's globals before its exit procs run.** What an exit proc, or a thread it waits for, still reads is on the heap (`create`),
    never a global list, string or table. The sanitizers say it: `heap-use-after-free` under `callClosures`.
  - A hook that runs each frame looks at a list's items in their place (`template p: untyped = list[i]`): `var p = list[i]` copies its words each time.
    What was refused by the system is asked for again after seconds, not in the next frame. `tests/test_restall.nim` has every hook: a new one goes in.
  - A check that runs at any hour runs at one: `tools/restallocs.sh` sets the app's clock. One of the graphics card's sets `gpuPassesWait = true`: a machine that
    has no pipelines kept draws the cheaper way until they are made, and the pixels are others.
  - A copy of a program (`fork`) has none of its threads: `noThreads.store(true)` from the start.
  - **Measure on a quiet machine, in turns, more than once**: the first table said a megabyte more everywhere (it was a build running beside
    it) and a turned picture twice as slow (that was true). A `DISPLAY` that is gone gives a table of empty rows, not an error.
- **What 0.99.59 taught** (keep to it):
  - **A parameter read by an inner proc or a closure is copied whole at every call** (docs/nim-bugs.md, 14). A proc given a picture, a file or a
    list that hands a closure to `parallelRows`, or has a proc inside that reads it, begins with `let src {.cursor.} = src` -- when the closure ends before the
    proc does, and only then. `python3 tools/closurecopies.py` reads the generated C; the nightly runs it. A result built in a variable a closure
    writes leaves with `move o`.
  - **No `createThread` in the kit or its examples**: `startThread` (`retroui/threadstart`), and what to do when it says false. A thread never
    started is not joined (`joinStarted`). `noThreads` makes a test of it.
  - A file of the user's is written with `writeWhole`, never with `writeFile`: a full disk empties it. **Nim's `writeFile`, `copyFile`, `close`,
    `flushFile` and `moveFile` to another disk say nothing when the last words do not get there** (docs/nim-bugs.md, 15): `writeWhole` (`sync = false` for
    settings and caches: no wait for the disk on the window's thread), `writeFully`, `copyFully`, `closeFully`, `moveFully` (`retroui/wholefile`). A test of it: `RLIMIT_FSIZE` of 0,
    SIGXFSZ ignored (`tests/test_v09959.nim`).
  - **The system fails, and the app is still there**: `FAULT_SEEDS="1 2 3" sh tools/faults.sh APP` after a change to what an app does as it
    starts. A folder made at the start is made in a `try`.
  - What a driver or the kernel fills in is a Nim object with the C compiler's layout (`{.bycopy.}`), never read at a number: on a 32-bit Intel a `uint64`
    stands at a multiple of 4. `tests/test_v09959.nim` holds Vulkan's limits to the header's places.
  - Android's `showSoftInput` answers whether anything came of it; so does most of its input method calls. One asked before the window has the focus
    is lost.
  - Android 8 with a password set starts twice: the first time with an empty /data, for the password (`vold.decrypt` says
    `trigger_restart_min_framework`). `settings put global require_password_to_decrypt 0` before the password is set.
  - The kinds of file an app opens are `opentypes.nim`'s, for every packager: a kind Apple or Windows has a name for goes in its one table. Files
    come as `sharedIn` on phones and in a page, as `openedFiles` on a desktop.
  - Work of the start that nothing on the first frame needs comes after it (`needInputMethod` in the X11 driver, the desktop's font looked up
    again): `strace -f -ttt` of `examples/hello.nim` shows what stands before the first `shmat`.
  - **Nothing may tick in the middle of a drawing pass**: `busyStill()` at its start (`present`, `pictureOf`, `pictureOnGpu`,
    `framePicture`, `overlayNow`). The busy box is a frame of its own, and an event may take the pixels a pass draws in away. Work done for a letter -- its
    picture, its font -- is in `busyQuiet`.
  - **What is drawn in a view that scrolls is put on by the kit** (`Cmd.fine`, `resolveFine`): a new kind of command is seen to in `fineMove`,
    `fineBox`, `rasterAt` and `quad`, or is one of the kinds that make their view go by whole units (`endFine`). What stays in its place in a view is
    drawn in `staysPut`. `tests/test_finescroll.nim` compares each.
  - A pressed face goes by `hit.down`, what acts on a press by `ui.pressed`: in a view that scrolls a finger's `down` is shown after `pressShowMs`. A new view
    that scrolls says `inScroller`.
  - Android's keyboard is started again on a box (`keyboardForget`) only once it was told what is in it now (`tellAround`), a frame later: started before, it
    reads the old text and takes its last word up again.
  - Mesa's processor-drawn Vulkan that crashes in code with no name: first with `MESA_SHADER_CACHE_DISABLE=true`. A folder of shaders kept over many
    runs gave back ones that did not fit; `tests/run32.sh` has a folder of its own.
  - Words drawn a piece at a time -- a digit each -- go across a right-to-left interface each by itself, and read backwards: place the pieces from the other
    end where `mirrorsNow()`. A code, a time, a phone number are written from their left in Arabic too; a date's wheels are not. Look at a new control with
    `setRightToLeft(true)` before you call it done.
  - What is kept for later is remade when it is not of what is asked now -- not when what is asked is not what was sent last: a sending put off in
    between leaves another's there (the keyboard told "da" of an empty box). And a fix for a phone's keyboard is tried on a phone's keyboard.
  - A list that what runs in its loop may add to -- hooks, the fonts first used -- is gone through with `eachHook`, or moved out first: Nim's `for` ends
    the app when a list's length changes under it.
  - `isThere(path)` (`uirelays/there`) for a socket or a device: `fileExists` is false for both.
  - A text box's hint is drawn when `hintShows(id, s)`, not when `s` is empty: a word may be composed in it.
  - **A Vulkan pass is pushed its whole block**, 128 bytes: what is not pushed keeps the last pass's numbers, or what the chip had.
    `test_vkpasses` compares a frame of several panes upright and not. What Android's Vulkan is told of a frame's changed part it hands on upside
    down (`SetSwapchainSurfaceDamage` in its swapchain.cpp): `vk.incremental` stays off there.
  - A picture read between its pixels by the GPU is sent with `edgeColors`: 0x00000000 is black to it.
  - polkit shows only what follows an `&amp;` in a policy's text: words in its place.
  - A browser's motion events are listened to at once, then asked for: Chrome has `requestPermission` too now, and refuses it outside a tap.
- **What 0.99.58 taught** (keep to it):
  - **An app that is a keyboard is an app**: what an app gets -- screen readers, a turn, a restart -- its service gets too, each half
    (`RetroActivity`, `RetroIme`) with its native in `android_glue.c` and its fake in `tests/android_mock`.
  - A key is typed by TalkBack's lift only when its node says it is one (`isTextEntryKey`; bit 8 of AndroidX's extras before Android 10), and
    pressed with `ACTION_CLICK` when it says it is clickable. A long press is asked for when it is long-clickable: `asExpandable`.
  - **Android 14 and later let a finger explore only while a service of an app's is bound.** `UiAutomation` alone, touch exploration asked for and
    `touchExplorationEnabled=true` in the dump, hears no finger: `InputFilterEnabled` in `dumpsys input` says it. `tests/android/reader/reader.sh`
    turns the system's own accessibility menu on for it. On Android 8 it is the other way: a reader beside others is told of no windows, one alone at
    times of none, or of all but the keyboard (its own too), until it asks again: the check's reader does (`keys`).
  - Before Android 10 a view in one with an `AccessibilityNodeProvider` is never found (`findViewByAccessibilityIdTraversal` stops there): the
    window's answer is an empty view's of its own there (`RetroAccess.answering`).
  - The screen where a password is typed is black in a screenshot on Android 16. What is there is asked of the reader (its KEY lines).
  - The keys of a check are found when they stand still in two pictures: a screen that turns moves them last.
  - A 32-bit run that skips is not a 32-bit run that passes: 35 tests of the GPU skipped themselves on GitHub for want of a library.
    Where one fails here and nowhere else, the driver is asked first (`GALLIUM_DRIVER=softpipe`, as `run32.sh` does), then the kit.
  - **`hash` of anything that may hold a float is `hashOf`** (or `hashF` of the float) where the hash stands for the value: a kept text, a memo, a
    picture's key. `hash(10.0) == hash(10.5)` in WebAssembly. A `Table` key is safe: it compares.
  - A stub library in the sysroot is made from Android's own symbol list, with its level's folder: what came with Android 8 is in `26/`,
    linked when `--min-sdk` says so. `tests/android/libscheck.nim` calls each once.
- **What 0.99.57 taught** (keep to it):
  - **A change for speed is kept when it is 3 % at least and the pixels are the same.** Two trees, the old and the new, run in turns on
    one thread (`RETRO_THREADS=1`), best of seven, nothing else at work; `RETRO_BENCH_HASH=1` gives `tests/bench.nim` a hash of each line's pixels. What
    was tried and left is said in the CHANGELOG, so nobody tries it again.
  - What is drawn by the dot (`rasterDots`, `rasterLine`, `rasterArt`) is clipped once, then goes along rows with a pointer. `rfill` for one pixel, or
    the global `fbW` read in the inner loop, is what made icons four times slower than they had to be.
  - **A slanted line's steps in the clip are found by division, not walked to**: step n is (2n * least + most) div (2 * most) across.
    `tests/test_v09957.nim` holds it to a plain reference at 100, 200 and 300 %.
  - `layerBox` of a layer of words may go past the canvas: whoever reads `px` by it takes `intersect(d.layerBox(L), d.bounds)`.
  - An object made by the hundred thousand with no way back to itself (`PObj`) is `{.acyclic.}`; as a value it was slower: its copies.
  - **A view of Android's laid into the window needs two things for a screen reader**: `info.addChild(view)` in the kit's answer for
    the window, and the finger's hover handed to it (`RetroAccess.hover`). `uiautomator` and `adb shell input` go past TalkBack's way of
    touching: only `adb emu event mouse` shows it.
  - GeckoView forgets that a screen reader is on when it is told as it begins: `readers` tells it again as each page has come. `uiautomator`
    turns the readers off while it looks, so it never sees a page of the engine's: a small AccessibilityService of one's own that logs the window's
    words does. Its `onMotionEvent` takes a source of `SOURCE_TOUCHSCREEN` alone; a screen with a pen says more.
  - Back is the app's or Android's, said once: the key that comes after it was left to Android is not the app's (`nativeBackLeft`).
  - What a machine happens to have is no choice of the user's: `retroapk` took GitHub's NDK because it was there. The kit's own way comes first,
    the other where that one lacks something (`lackingIn`), and it is said. The kit's jobs name theirs (`RETRO_ANDROID_TOOLCHAIN: clang`).
  - What an engine keeps is counted, not guessed: `am dumpheap`, the instances of a class, after 48 pages opened and closed. The process's
    size alone goes up and down by more than that.
  - A lines-box is a page to a finger: it pans what is longer than it shows, a tap puts the caret (`fingerPans` in `editAt`).
- **What 0.99.56 taught** (keep to it):
  - **A texture is asked for where it is drawn from, never kept from the frame's start.** `maskNow` was the mask atlas as the frame
    began; the long rest made another, and a picture made between frames drew from a texture that was gone. What changes what an atlas holds moves
    `atlasMark` on, and a frame kept to be drawn again (`gpuOverlay`) looks at it.
  - What does not fit an atlas goes through `drawnAside`, in every proc that puts something in one: `if e.w < 0: return` draws nothing.
  - What hangs from a control is placed in `popupRoom(control)`; `ui.h` and `ui.w` are the window's, half of which may be past a fold.
    `tests/test_foldables.nim` has each kind: add a new one there.
  - **An app's own number is not written over by where the kit had to put something** (a split's `pos` on a fold).
  - iOS's names newer than the oldest Xcode in use are asked for as the app runs (`NSClassFromString`, `valueForKey:` in a `@try`), typed by a
    protocol of the driver's own: the file builds with every SDK. `python3 tools/uikitcheck.py` reads it here; a call it does not know is looked
    up in Apple's documentation and declared in `tools/uikit/UIKit.h`.
  - **A check that ends with no results has failed.** The audit on Android 16 never got past Back; its script took "no such file" for its
    results for many releases. And a check that fails on GitHub's emulator twice at the same place is not "a slow machine": it was the
    kit. An emulator of that Android can be run here, with no KVM, given its time (`ro.hw_timeout_multiplier`, an image with no Google apps).
  - One press can reach an app from two sides (Android 16's Back: the input queue and the listener): the glue keeps when each spoke
    (`backOfInput`, `backOfListener`), `tests/android_mock` has all their orders.
  - What is asked of Java and changes with the phone's settings is kept until `systemRelays.configured().count` moves on, never by
    `javaPosted()`: that one moves with every word from an app's glue.
  - Another part of Android asked by reflection has a class of its own (`RetroFold.java`) and a made-up phone in `tests/android_input/fake`.
- **What 0.99.55 taught** (keep to it):
  - **A parameter's name is part of the API.** A new one beside the old: an overload with `[S: string](caption: S; ...)` and
    `{.deprecated.}` -- a call by its place goes to the other, only one that writes `caption =` comes there --, `oldParameters` of
    `appcheck.nim` for `retrokit check --fix`, `tests/data/oldnames.nim`, `docs/moving-to-1.0.md`.
  - A text on a control is `label`, a message's words are `message`, what opens has `hide`/`close` with the same noun. `openApp` is a
    window's alone.
  - `docs/api-own.txt` (`tools/apicheck.py write`) has the calls of the kit's own modules that no page names. A new call for apps gets its
    page, or it lands there and is promised to nobody. What my apps call without a page: `tools/api-kept.txt`.
  - A view laid under the app's picture keeps itself to a screen reader (`glueView`: read; a video: its name alone).
  - All that is deprecated goes with 1.0: look for `gone in 1.0`.
- **What 0.99.54 taught** (keep to it):
  - **`{.gcsafe.}` is part of the API**: a call of a hook (`compressPieces`) or a forward declaration without the pragma takes it from every
    proc above, and an app that calls one of them in a job no longer builds. A hook is called through a proc that casts
    (`inPieces`); a proc declared ahead says `{.gcsafe.}` there. `tests/test_v09954.nim` has the ones apps use.
  - Mine are the apps that find it: `sh tools/apps.sh [Jamra nowplaying ramsa qaws]` before a release (their sources go to build/, never into
    the repository).
  - `sh tools/lookdiff.sh` before a release too: a page of every control that no longer looks as it did. A picture that comes and goes
    between two runs of the same tree is a race in the control, not noise: that was the file picker's focus.
  - A dialog that waits for something says whose the keys are (`focusNext()` once `canInput()`), or it is whoever is drawn first.
  - Android's glue is tried on Linux (`tests/android_touch/run.sh`: `android_glue.c` itself with made-up events, under
    AddressSanitizer): a change to touches or pens starts there.
  - Android's keyboards (`--ime`) are Android 8's and later: 7 moves their window's picture.
  - What the lessons' first page says is run (`tests/first/guide.sh`): a block after `<!-- guide: run -->` is a command of the test.
  - What a view keeps between frames is let go of when it is no longer drawn, the large ones by the clock (`letLargeGo` in
    `markdown.nim`); `endFrameHooks` stay as they are while they run: a hook that is done sleeps, it does not take itself out.
  - A folder is listed on the drawing thread nowhere: `folderAsync`, `later`, `askNow` -- `networkDisk(path)` where a local
    disk is read at once for speed.
  - `tools/soak.sh` as another user still writes wherever that user may: its app gets folders of its own and sees no others.
  - A script of the Universal Shaping Engine: its letters' kinds are `tools/genindic.py`'s; where HarfBuzz has one elsewhere than
    Unicode says it is in `MOVED`.
- **What 0.99.53 taught** (keep to it):
  - `int` has 32 bits in a browser and on old phones: `int(h)` of a hash is a RangeDefect there. Mask first, then make it an
    `int` (`int(h and uint32(last))`). `sh tests/run32.sh` and a page (`tests/web/run.sh`) after a change to ids or hashes.
  - **What is out of sight costs nothing but the look at its place**: a new shape or text is tested against `curClip` before anything is
    worked out for it (`roundPath`, `textWith`). `tests/bench_table.nim` has 3,000 rows out of sight; run it before and after a change
    to what records a frame, `tests/test_golden.nim` after.
  - A table with a fixed number of places has a page that is longer: the ids' was 512 (`moreIds`).
  - A system view under the app (a web page, a video) takes its own presses: what closes on "a press beside" asks `pressedBeside`,
    and a bar over it says `keepsKeys`, or the page loses the keyboard and what was chosen in it.
  - A press on a phone is often long. `holdToo` for what only presses; without it for what has a menu of its own on a long press.
  - Whatever opens over the page ends at `popupFoot()`, not at `ui.h`.
  - Android refuses a frame that comes at the size before ("rejecting buffer" in the log, nothing said to the app): `sizedLately`
    draws again when the size stands.
  - A browser gives the whole screen to a press alone, and the user takes it back without asking: a driver says what is so with
    `fullScreenIs`.
  - **The CI leans on no site twice**: `sh tools/retry.sh` before what fetches, `actions/cache` for what is fetched each time, a test
    that asks a real site says so when that site is busy, and passes.
  - A check in the emulator that found no results file passed: `cat` says "No such file" on the same line there. A script asks for a
    line that says PASS, not for a file with something in it.
  - A runner that stops for 140 ms now and then does so in every scene: `tools/bench.py` holds a scene's slowest frames to what
    the scenes had as a rule.
- **What 0.99.52 taught** (keep to it):
  - Qaws, Ramsa TV, Now Playing and Jamra have repositories of their own: the kit links them, and keeps no copy. What
    one of them had to make for itself (Qaws' engine) comes into the kit or a package, with a check of its own.
  - **Android's emulator runs without KVM** (BUILDING.md), so what needs Android is tried, not guessed: `tests/android/gecko.sh`,
    and the kit's other checks there. "Vulkan on the emulator" had been mended by its device type; the emulator says another.
    `softDevice` goes by the name.
  - A view that lies under the app's picture is handed its touches by Android itself (`passZones`): say each frame where the app's
    controls lie over it, and say it again in the frame a dialog or a popup closes.
  - What GeckoView's Java gives back to a page's script goes as a String: a JSONObject or a JSONArray is refused there, with an error
    only its console shows. The extension's background begins seconds after the first page: what counts for that page
    is what the profile kept.
  - Two hearings of one press: the engine's own date field opens and shuts. A page's script that takes over says
    `preventDefault` after the page's own have had their turn.
  - A state read by other threads is an `Atomic`, a switch that is seldom turned too (`profOn`): ThreadSanitizer is right about it.
  - A picture's soft edge is a cost for each of two thousand sprites: `tools/bench.nim`'s "turned" on a GPU before a change to
    `gpuTurned` is done. The CI's Performance job runs on Macs with the GPU, on Linux and Windows without.
  - What is loaded for one question (a model of 780 MB) has an end by the clock.
  - Every filter of Retro Atelier keeps three rules (`tests/test_atelierextras.nim`, its end): one step to undo and nothing left of
    it, the same picture with any number of threads, nothing outside the selection. Chance is seeded by the row, not
    by the piece of work.
  - A document is "not changed" only by `stillModified` when the kit drew in it for itself; `modified = false` means saved, and the
    file it came from is forgotten then.
  - Job logs of a public repository are read without a login: `api.github.com/repos/foxoman/retroui/actions/jobs/ID/logs`.
  - **A `ref` made on a thread and given to another**: `handOver()` (`busy.nim`) is the last thing the thread does. ORC keeps its list of
    possible cycles for each thread, with each cell's place in it. `sh tests/orccheck.sh` runs the tests on a copy of Nim's library that
    says so each time; run it on what a new thread touches.
  - **Android gives the activity a Configuration; the asset manager it began with stays as it was** (its density above all). What
    comes with `onConfigurationChanged` is the truth (`nativeDensity`).
  - `frameRelays.setFullScreen` missing falls back to maximizing, which a phone does not know: a relay a driver leaves out is
    looked for from the app's side too (`tests/android/auditcheck.nim` has full screen, the density, a slider's swipe).
  - **A control dragged one way asks `dragsAlong(hit, id)`** (`dwUpDown` for one that stands), never `ui.dragsActive = true` as it is
    pressed: a phone's settings page is full of sliders and switches, and a swipe begins on one of them. `drags = true` is for what
    is dragged both ways (a knob, a canvas, a map). `tests/test_v09952.nim` swipes, drags and taps each of them in every look.
  - A window's image that is turned (`GTex.turn`) is as high as the frame is wide: compare `texSize`, not `w` and `h`. A window at rest
    gets no second frame to mend the first: a changed size is seen to in the frame that finds it (`tests/test_vkwindow.nim`
    makes its window larger).
  - What the GPU drew into a texture has its rows from the foot (`TexTile.fromFoot`): `tileUv` alone turns a place on a picture into one in
    its texture.
  - A press may be given twice: once more in the next frame when what was under it had moved (`pressAgain`). What a press
    resets, it must not reset the second time.
  - An option of the system's may be read wrongly by the system (Android 16's `configChanges`): the sources of each version are at
    dl.google.com (`sources-31_r01.zip`, `source-36_r01.zip`): read what its method does before going without it.
- **What 0.99.51 taught** (keep to it):
  - A font's file is read where it lies: `CffView` and `ttf` map it and make the letter asked for. Whatever makes all of a
    big font's letters first is felt at the first Chinese word. `glyphPoints` gives a letter's outline whatever the font's
    way; `fontBytes` alone is the file's.
  - A step left out at the start had warmed something up: with the GPU's start-up test kept from before, the
    spare texture was first made in the middle of a pass, and an effect was drawn outside of any. Try a start and
    the next one (`tests/vulkan.sh` does: one cache folder for all of them).
  - What is kept between starts (`drawn-right.txt`, `paces.txt`, `views-under`, the letters) names what it was true for
    -- the driver, the kit's version, the screen's rate --, has an end, and a damaged one is no file.
  - A bounded list that learns says what it gives up when full: the letters' list was full, and stopped learning.
  - Work in the time a frame leaves over stops by the clock, in the middle of a line if it must (`aheadUntil`), and is
    not done while the frame begins late on purpose.
  - Look at where a file is before what its name has in it: a program in `build/vulkan/` was "the GPU's driver".
  - What is cut to its ink has lost its width: measure an emoji, a word, before the cut (`EmojiPixels.wide`), against one
    of its kind.
  - A control that sizes another asks it (`segmentedWidth`), never a sum of its own.
  - A style's colors and a style's drawing are two wishes: `keepLook` is the first alone. A control that takes a style asks
    `styleDraws`, not `styleOn`, before it leaves the look's way.
  - The GPU's edges are compared with the CPU's (`tests/test_gpubackends.nim`), not looked at alone: "soft" in a doc
    comment was true of one of them.
  - A row's words given to the kit are translated by the kit, once: `rowOf` is what a caller that did it already uses, and
    nothing is copied where there is no language on.
  - RetroIme runs before the phone is unlocked: nothing there reads the app's own storage without `open`
    (`safe(context)` is the other one). `tests/android_mock` runs a keyboard's start, its unlock and its end.
  - What is due and cannot be done where the app is now (a trim while it is away) is done or not due: `max(1, ...)` of a time
    gone by is a loop that never sleeps. A state that returns early from `endFrame` is tried with `frameWaitMs()`:
    -1, or a long wait (`tests/test_v09951.nim`: paused, hidden).
  - A wait in slices cannot tell its end from a wake by the clock: `waitInterrupts()`, `uirelays_wakes()` count them. What
    posts wakes the loop (`interruptWaitEvent`), and is taken as the frame begins; no poller looks for it.
  - Two readers of one intent: the one that takes it (`takeShared`) leaves what is another's (`RetroDevice.linkOf`).
  - One site is no part of a build: the CI's compiler comes from its cache, a site, or its sources, in that order.
- **What 0.99.50 taught** (keep to it):
  - Whoever holds a lock calls nothing of the app's or the kit's that may draw: `fontsHeld` keeps `busyTick`
    quiet. A hook called "now and then" is called everywhere.
  - A command that keeps a point beside its box (`imgArena`, `pathArena`) moves it in `mirrorCmd` too; each kind is
    drawn right to left in `tests/test_v09950.nim`. The `else` branch there is right for a box alone.
  - A renderer that gives up lets go of the window it had (`letWindowGo`), also after a start that failed
    half way: a surface belongs to one of them.
  - What comes from another thread in several kinds (letters, keys, a word composed) waits in **one** list. Three
    lists lose the order, and a correction is an order. Bounded lists say what they do when full: these grow.
  - A box takes its frame's key first, then its letters: a key or a press that came after letters waits for the
    next frame (`waitsForText`). Try a text box with everything in one frame, as a scanner sends it.
  - After a release its CI is read (`gh run list`, `gh run view ID --json jobs`) before the next one is made: 0.99.49
    failed five jobs nobody looked at. `tools/cicheck.sh` has those steps now (guide-words, guide-looks,
    thirty-two-bit).
  - An id is a `uint32`: never `int(id)`, which half of them do not fit in a page. `keptText(id)` and `hash(id)` take it
    as it is. A hash cut to a table's size is masked before it is an `int`.
  - A profile, a cache, a build's file made by one compiler goes to another by its text.
  - A program in a test that failed leaves its report, and the next run of it waits at the "stopped" screen: a test
    with a window has a data folder of its own.
  - A test types, runs a frame, then presses Enter: typed and pressed in one breath hid a path bar that no hand
    could use. (The kit now takes them apart by itself; what a box remembers between the two is what to test.)
  - A word being composed is the user's text to the user: it is laid in the line, seen in every editor, and
    settled by a press. `ui.composing` is not in the app's string: an app that reads it at a press has it
    settled by then.
  - The kit tells the system's keyboard what is round the caret (`noteTextAround`) at the frame's end, with how much of
    the keyboard's own words that has in it (`nativeSaid`): what is told late never undoes what was typed since.
  - A text's color has its alpha in the command's high byte, as a fill's: 0 is all of it. A see-through line is
    laid down once (`lineMask`) where its letters may lie on each other: joined Arabic, outlines, marks.
  - Emoji are glyphs of a face that is no font (`fEmoji`), made by gfx (`emojiOf`), only in the interface's text:
    `shape` alone gives a font's glyphs, for a PDF, a canvas, a report. A new reader of `Run.glyphs` in gfx
    skips `fEmoji` or draws its picture.
  - The system's text is asked for a whole line only where it finds fonts by itself (`systemLays`); X11's does not.
  - Java that can be run is run: `tests/android_input` has the few classes of Android a file needs, written
    small, and `tests/android_mock` runs the driver: it found that letters and keys said in one breath came
    out of order, which no test that types slowly could.
  - Android makes a view anew when the phone turns, and may take the old one down after the new one is up:
    `surfaceDestroyed` lets go of its own window alone (RetroIme's `now`). A finger's moves, 120 a second, wait
    as the last place of each finger; downs and ups all wait.
- **What 0.99.49 taught** (keep to it):
  - A struct shared with C is written once a side and its size asserted on both (`static: doAssert
    sizeof(NEEvent) == 76`, `_Static_assert`). No third copy in an `emit`. Before a release that touches a
    driver: `python3 tools/maccheck.py` (zig, 6 minutes): nothing else here compiles a Mac's C.
  - What a command draws is hashed by what it is, a picture's part that changed by the tiles it lands on
    (`present`): a new kind of command that draws a `Bitmap` is added there too, and to
    `tests/test_v09949.nim`'s list of ways.
  - A view that fills its box draws with `beginView` / `endView`; no `fill` and `fieldFrame` of its own.
    The corners are drawn over the content in the color the view is on (`groundAt`); a card drawn at its end
    says its color as it begins (`promiseFill` after `reserveFill`), or the corners take the page's.
  - A view's scroll bar is within its frame in the newer looks: `scrollBarFor(..., viewBar(r), ...,
    paint = not glassLook())` moves it, `beginView` draws the face over the whole of `r`, `scrollBarPaint`
    the bar over that. The content takes `barRoom()` less: nothing on a touch screen, the line is over it.
  - The window's mirroring moves what is drawn: `if ui.rtl: r.x + r.w - ...` round a drawing moves it
    back. What must not be turned round -- a tick, a clock -- is drawn `unmirrored(r)`; the frame of what
    keeps its sides (a text) is drawn outside `beginKeepSides`. Every sheet of controls is looked at in
    Arabic too: a bar was at the wrong end, and every check mark turned round, for many releases.
  - A trial that begins anew when the screen's rate changes never ends on a tablet: it changes under every
    finger. What is measured is kept for each rate (`pacing.nim`), what is tried is off until it is proven,
    and a part that does nothing says why in the report ("none yet" cost a release).
  - What is freed counts as a frame's work: a job's value, what its work held (`leaving` in `jobs.nim`).
    Free big things while nothing moves, and give a span to whatever may take a millisecond.
  - What draws again without a new frame (`redrawTimed`) puts back the arenas to where the frame left them.
    A soak clicks, and a click makes a frame: the leak only showed when nobody touched the app. Measure
    an app left alone too (five minutes of a spinner), not only one in use.
  - A state that says "no" until something happens is wrong where that something never comes: text was
    refused until a first key told it was no shortcut's (`textOk`), and a phone's keyboard, an input method,
    an emoji panel press none. It says what it refuses now (`textOff`). Try each text box with
    `Input.insertText` and `Input.imeSetComposition`, not with keys only.
  - A page may be served by a host that packs nothing: the page unpacks what it needs itself and checks the
    hash of what came out. What replaces a file that is not there is tried in a test (tests/web/start.js: a
    404, a page in its place, one changed, one cut).
  - In a page a face of the kit's may be on its way (`pageStood` in typeset.nim): its letters are drawn in
    another until it is there, and `pick` stops at it -- the next font in the chain is asked for only when
    this one came and lacks the letter. What is made once (a PDF, a kept picture) calls `pageFontsNow`.
  - A view over an app's rows (`tableview`) never changes them, and says everything in their numbers: an
    order of ours in the app's `seq` was a bug in every app that kept an index.
  - A poller goes out as its work ends (`pollersNow` in `pump`), not at the next frame: at rest there is none.
  - A look is judged by one app drawn whole in all six, light and dark, side by side -- not control by
    control: a square table beside a round list box, raw blue bars, a lit menu stood there for months.
    A picture kept as right (`tests/golden`) can hold a bug: look at it when it is made again.
  - A profile given to Clang leaves out what never ran (`merge -sparse`): with it, a function the run did
    not reach is built for size, and a PDF or a photo would be slow. Before a release: `python3
    tools/kitprofile.py` (a quarter of an hour) makes `src/retroui/kit.profile.z` again.
  - A program in `tests/` or `tools/` never reads the system's font (their `config.nims`): one that must
    has a `.nims` of its own beside it (`tools/tinythreads.nims`).
- **What 0.99.48 taught** (keep to it):
  - A control that takes the height left asks `fillH()`, once, right before its `place`, never
    `remainingH()`: it leaves room for what the app writes under it, measured the frame before
    (`restTails`, as a column's `spring`). `remainingH()` is all that is left: a window drawn whole.
  - Apple's clang is the only one that stops at a C function called before it is declared:
    `python3 tools/corder.py` reads the kit's C and Objective-C for it (0.99.47 did not build on a Mac).
  - A web page's start waits for nothing the first frame does not draw: the program, the app's files and
    what it saved asked for side by side in `boot`, a kit's face only when `retro_faces_first` names it.
    Look at what a page fetches, and when, on a slow line (`Network.emulateNetworkConditions`), not on
    localhost: it was 1.4 MB of fonts before the program for a year, and a comment said otherwise.
  - The words over the canvas are laid when the program rests, or every other second when it
    never does. An engine that shows pages tells when one changed (`webNativeTells`); a poll keeps an
    app awake.
  - What a tiny program does not need stays out with `when defined(retroTiny)`, `openApp`'s and the
    macro's defaults made so that nothing names it; a hook set at a module's top level keeps its code in
    every program. `sh tools/sizecheck.sh` holds the sizes. `sort` in the kit's core is `rawsort`'s,
    one for every type; `std/osproc` is not in it (`shellask`).
  - The starting apps (`retrokit new`) are seen first, by everyone: every button in them does
    something, nothing is cut off, one scale on a chart. `sh tests/first/run.sh` uses each.
  - A script's syllables are put in order before a font's features and again after
    (`otindic`; `otuse` for Sinhala, Tibetan, Javanese...); `tools/genindic.py` makes its table; a change is held to HarfBuzz on random lines, not on
    words that looked right.
  - A second Vulkan driver finds what one forgives: the tests run on VROOOM too
    (github.com/google/vrooom, `cargo build -p vrooom-icd --release`, `VK_DRIVER_FILES=its.json
    RETRO_TEST_GPU_API=vulkan`).
- **What 0.99.47 taught** (keep to it):
  - A part that should make something quicker proves it on the device: it is tried on some of the
    inputs and left on the others, the screen's own times compared (`retroui/pacing`), and it turns
    itself off where it does not help. "Low latency" made a tablet slower for two releases, and no
    test here could have known.
  - What the kit holds goes in with its first use, never at a module's top level: a hook set there
    (`beginFrameHooks.add`, `rasterTurned = ...`) links its whole module into every program.
    `why.py`'s way finds them: a symbol build, the relocations, who keeps whom (`retrokit small
    --why`). A driver's exit hook that names a table keeps the driver: put it behind a pointer made
    with the first use.
  - A number for memory is the program's own (Private_Dirty after `sync`), beside the resident one: a
    freshly written binary counts as dirty, and shared libraries are not the app's.
  - A panel clips at its own place in every look. "A little more so that the shadow shows" is a row
    over the bar above it in somebody's app; what runs up under a bar is asked for by the bar
    (`barFoot`).
  - A small mark (`badge`, `statusPill`) takes its cell's place and draws at its own width: a form's
    field and a fixed row cell are as wide as the row. Every new one is looked at in a `form`.
  - One tone from one accent: a look that mixes the app's accent with a color of its own gives mud
    for half the accents. Every look is tried with three (its own, an amber, a navy;
    `tests/test_inks.nim`).
  - A width is scaled once. `row`, `dialog` and `form` take design pixels, a control's `w =` the
    screen's (`dp(60)`): the wrong one is right on a PC and wrong on a tablet of 200 % -- two hundred
    places in the examples and the guide, and every message box, for many releases
    (`tools/scalecheck.py`). `python3 tools/twosizes.py ./app` lays the picture at 200 % beside the
    one at 100 %, halved: what is not the same is a fault. Every example is looked at so.
  - A frame of the app's own is the system's as far as it goes: Windows keeps the borders and the
    snapping, a Mac its three buttons; the kit draws only what is not there (`FrameRelays.setUnified`,
    `titleRoom`). What is empty on a bar is found at the frame's end: a press nobody took.
  - An id that two calls share in a frame is `Id(fnv(...))`: `makeId` and `idOfLabel` number a label
    asked for twice.
  - A permission is named where it is asked, as a constant (`spCamera`): `retroapk` reads the
    compiled code, and a variable would bring every part's permission into the APK.
  - Docs grow by a line a release until nobody reads them. A release's notes go in the CHANGELOG and
    the skill's CHANGES; the README, llms.txt and the manual say what **is**, with no version numbers,
    and are cut when something is added.
- **What 0.99.46 taught** (keep to it):
  - A look that copies a system's is checked against the system's own picture: the same page drawn
    by both at the same size, put side by side, colors read off by the pixel. Numbers from a page
    about it are where to start, not the proof.
  - After a look changes, every guide example is drawn in it, light, dark and with a finger
    (`SHOTS_AUDIT_LOOK=lumen SHOTS_AUDIT_ALL=dir`), and looked at: the tests passed while
    `button(accent = true)` was white on white in Glass for two releases.
  - A look drawn by styles needs its own branch wherever a control's shape differs, not only its
    color: 3.1's triangles, dotted focus and embossed gray words stayed in the newer looks until
    each was asked for by the look (`dropArrow`, `ringForDots`, `boxChevron`).
  - A see-through color is drawn as what it comes out over (`lumenWords`): words and nine-patches
    take no alpha here, and a card in another scheme's colors (`withTheme`) must not let the
    page's through.
  - Ink belongs to a surface, not to the scheme: a bar or a row says its ink with `beginInk(kind,
    ink, face, muted)` ... `endInk`, never by setting `th.text` for its body -- a control with a face
    of its own on it then took the bar's white on its white. A control asks `bareInk`, `hereInk`,
    `hintInk` for words on what is under it and `inkOver(face)` on a face it drew; every new control
    goes in `tests/test_inks.nim`'s list and passes there.
  - Two options of a control are tested together, not each alone: `isDefault` and `accent` each read in
    Harmony, both at once were white on white for months. The guide's examples, measured whole
    (`SHOTS_INKS`), found it and twenty more that a list of controls had not.
  - Black is not a color to give a symbol on an accent: `image` takes pure black as "the text's own"
    where symbols are lines, white in a dark scheme. A scheme's on-accent black is `color(1, 1, 1)`.
  - A card in a color of the app's own takes the look's other scheme (`schemeOn`), not a control by
    control repair: the looks' dark controls are already right on dark.
  - A press has one owner, and the order is docs/hig.md's "One press, one owner": a control asks for a
    hold with `takeHold(r)` (not `ui.rpressed`), says its drag has begun with `keepPress()`, and
    `tests/test_presses.nim` plays it. A new gesture is a row in that table and in that test first.
  - A cache with a fixed count is counted against what one screen may show: eight pages of HTML were
    kept, nine blocks on a page laid each other out anew every frame, and no test saw more than a
    slow scroll. What is on the screen is never let go.
  - What four parts of one drawing each decide by themselves they will decide differently in one
    frame (`liftMenu`'s blur by its cost): it is decided once, for the frame, and handed to them.
  - A dialog's room is asked of its last row before it is laid out (`setFootGap`), not found
    after: a frame drawn twice to find it is a frame that jumps.
- **What 0.99.45 taught** (keep to it):
  - A module the web builds without threads is checked so before a release: `nim check
    --threads:off src/retroui/<module>.nim` for each one a change touched (0.99.44's `jobs` used
    `inNanoseconds` that only the threads' build brought in, and Pages failed).
  - What every app drew by hand with its own keys becomes one iterator of the kit's
    (`visibleCells`): the cells' ids from the index and a key, never from the order they are
    drawn in, so the focus stays on a cell as the list scrolls; a move to a cell out of view
    takes its id there (`interact(tid, tr)`) so the focus is not lost before it is drawn.
  - A wait that cannot be measured here is built as a small object with its decision pure
    (`GlassPace`: `note`, `due`, `held`) and tested by feeding it numbers; what a device must show
    is said so in the changelog, not claimed.
  - A controller that acts on a measure learns from its own acts: a hold that brought nothing
    sooner makes what follows the floor, so a wrong guess costs one refresh, never a halved rate.
  - A proc nested in another that uses the outer one's locals is a closure: its room is made at
    every call of the outer proc -- before an early `return`, on a path that never calls it. In
    code asked each frame (`systemPrefs`, 0.99.44) that is an allocation a frame: a template, or
    a proc that takes what it needs. The Performance run's "allocations a frame" (0 against 1)
    found it; test_noalloc checks such calls by name.
  - A press goes to what is on top where it went down; a backdrop (a feed's row) is under what is
    on it, so it is recorded as `whole`: every control on it, of any size, takes its own press.
    What a control does not use it gives back (`passClick`) -- never the backdrop guessing from
    sizes (a part had to be half its container: a block filling a row was not one).
  - Whether a press is a finger's is the press's, not the system's (`Event.fromFinger`): a desktop
    with a touch screen gets a phone's pan, long press and snap for that press and keeps its sizes.
    A driver marks what its system marks (Windows' extra info, XInput 2.2's emulated flag,
    `wl_touch`), never guesses. The system's mark is cast, not converted (`cast[uint32](...)`):
    `int32(...)` of a mark past its range raises in a release build too -- the first touch would
    have ended the app; a message sent under Wine shows it, `nim check` does not.
  - What every app draws by hand to follow a look becomes the kit's own part with a body
    (`appBar`, `tableItem`): the face and the ink are the kit's, the layout the app's. Its height
    comes from the frame before (kept by its key), as `tableGroup`'s; the theme's ink is set
    for the body and put back after, so the kit's controls in it follow by themselves.
  - A template that takes a body has no defaulted parameters before it: a trailing block binds by
    position, not to `body` -- overloads of fewer parameters instead (`tableItem`).
  - A cheap form of an effect keeps what the effect means: a blur's tint made solid was right for a
    glass card and wrong for a dimming -- the page went black. Ask what the caller draws it for
    (a dark tint under half there dims), not only what is cheaper.
  - A call keyed by the caller (`liftMenu`) checks it is the one the state is for -- a list's
    rows given one key each drew the lifted menu once a row; the rect the state holds says which.
  - What the kit draws under a system's bars it draws whole: Android 15 puts its own gray scrim
    over the navigation bar unless told not to, whatever the app painted.
  - A design shown as a before and after (an app's release video) is read for what it fixed --
    the gap under a dropped menu, the weight of its words, a box one line high that grows --
    and done in the kit's own controls, for every app; the app's own names stay out.
  - The maker's tools that hook into every frame as they load (`inspect`, `drive`) are behind
    `when not defined(retroLean)` in the umbrella: a module that adds to `beginFrameHooks` at its
    top level is linked whole, whatever `--gc-sections` leaves out.
- **What 0.99.44 taught** (keep to it):
  - A look's new faces keep what the system asks of every face: More contrast's line that shows
    (`moreContrast`) went with Glass's old faces and came back to Liquid Glass's after test_apple
    said so -- a look remade is checked with the accessibility settings on.
  - A design the person names comes from awesome-design-md (github.com/VoltAgent/awesome-design-md)
    through `useDesignMd`; the skill names it for every app whose look is open. Its files' names
    for colors were counted across the collection before the reader was written (`primary`,
    `ink`, `canvas`, `hairline` in nine of ten; the rest by their kin), not guessed from one.
  - A look remade after another kit (Liquid Glass, after UiUi) goes through the look's own
    primitives -- `glassFace`, `glassWell`, `glassAccent`, `glassTrack`, `glassBlue`, `glassKnob`
    -- so every control that uses them follows; a control with a shape of its own (the switch's
    oblong knob, the stepper's one capsule) gets a branch of its own. The kit's own drawing
    helpers do it (`liquidFace`), the other kit's code is read for its numbers only.
  - A look made of styles is put where the app has not put its own: the Web look writes each
    kind's style at the frame's start and remembers what it wrote (`webPut`, `webOwns`); a style
    that differs from it is the app's and is left alone, and the look off takes back only its own.
  - One color is enough for a whole look when the rest follows it: the grays leaning to its hue
    as much as it is vivid, the words on it by its brightness. A gray gives neutral grays (tested).
  - A start is measured from the process's start to the first frame shown, then traced
    (`strace -f -tt`): four `fc-match` runs and a `gsettings` run were 50 of 60 ms. An answer the
    system gives slowly is kept between starts and checked by what it comes from (the settings'
    files' stamps), or asked again off the frames' thread for the next start.
  - A target that the drawing itself cannot meet is said with the number that shows it (a 1080p
    frame on the CPU is 8 MB): what was reached and what was not, both measured, in the changelog.
  - `fitMetrics` is above the looks in core: what it needs of them is set before it is called
    (`webRoomy`), not read across the module.
  - A new enum's values are searched for first across the kit (`grep -rn "\bmsCircle"`): the
    guide imports every module, and `msCircle` was tilemap's.
  - A control of the kit's own binds its popover and check boxes to state kept between frames
    (`multiOpen`), never to a `var` made in the frame -- a debug build says so (0.99.43's check).
  - Pictures of the guide that change by the date, the disk's room or an animation's phase are
    put back after a run (`git checkout` of those), measured by how many pixels differ and looked
    at side by side where it is unclear; a look's restyle changes many, and those stay.
  - The suite run here in parts names its tests, and so skips tests/runall.sh's check that every
    test is in `retroui.nimble`'s list: 0.99.43's CI stopped on test_v09943 left out. Before a
    release, `sh tests/runall.sh` is asked for that check alone (a new test in the nimble list).
  - A check of how a library behaves is made only where the library is: a 32-bit runner had no
    libcurl, and the kit's fallback (the curl command) cannot tell an upload as it goes.
  - A page the web tools may not fetch is opened in the built-in browser when the person asks
    for it to be studied: its colors and shapes read from the page's computed styles, nothing of
    its code copied.
  - A new RETRO_* switch the kit reads gets its proc in `switches.nim` (test_switches): RETRO_ACCENT,
    RETRO_FOLD and RETRO_FONT_LOOKUP came without one. A compile-time proc (`coastFiles`) is left
    out of the designer's registry (gendesigner), and `tools/android/build_dex.sh` runs after any
    change to the Java (test_apk; ANDROID_JAR of API 33 or later).
  - A part kept between frames (`memo`) is made again while anything in it moves: a frame it asked
    for is counted, not compared with the soonest asked (`wakesAsked`), and a scroller in it that
    still moves keeps it running -- an app keeping its scroller outside the memo was the sign.
  - Work that can wait a frame is done off it when the frame cannot know its cost: the system's
    font for a letter is looked for on a thread and the letter drawn the frame after; what a
    font varies is kept, not varied again for each size.
  - A wait the frame report cannot name is named where it can happen: a GPU pipeline made in the
    frame, each job's onDone and what its work held -- "not running" with no name sent the app's
    maker guessing.
  - A control bound to a variable answers questions about itself without a second `idOf`
    (`hasKeys()`, `peekIdOf`, `firstIdOf`): asked again, `idOf` is another id by design.
  - A source made by the kit (the land's tiles) goes through the path a service's tiles take --
    the same jobs, the same vector drawing, the same labels -- so the map's buttons, scale, zoom
    and markers work on it unchanged; data the workers read is made once on the app's thread and
    never changed after (the finer countries in slots written once).
  - A cache's age belongs to the file, not to the reader: a kept tile's time is the day it is kept
    until, so whoever reads it later -- a map of a week's tiles -- agrees with whoever kept it.
  - The frame drawn whole is the specification of every shortcut (tests/test_oracle.nim, after
    GPUI Fast): a change to what is drawn again, moved or kept runs it, and a new kind of control
    goes into its window. It found what no picture test had: a scrolled view's own fill a pixel
    past its edge, left behind when its pixels were moved.
  - A key for what is kept leaves out where the thing is when what is kept does not depend on it:
    a shape's points hashed from its first point (`endPath`), its box's place mixed in apart, so
    the command's own hash still tells every place from another and the GPU's kept tiles are
    found again for a shape moved whole pixels.

- **What 0.99.43 taught** (keep to it):
  - A look an app built by hand is the kit's to give: Rate Monitor's own button, segment and field
    styles became a `ControlStyle` for every kind of control and `styleAll` from a few colors; a
    control that draws itself reads its kind's style first (`styleOn`), the look's way after.
  - A frame's time is the frame's: `ui.now` is the frame before's until `frameSetup` sets it, so
    a wake asked before that (`fadeThemeStart`) was already past and let go of. Ask for a frame
    after the frame's time is set; a due wake is the frame's own, so the frame's asks are not
    lost behind it. A fade at rest is checked with real clicks (a script's frames never rest).
  - A scheme set in a frame repaints what the frame began with (its ground) and the frames after
    whole: the app's `invalidate()` for two frames was the kit's to do.
  - An id from a variable's place on the stack is unstable by nature: the kit knows where the
    frame's stack begins in every build and gives such a widget its place among the others, as a
    label's -- four hundred of Retro Atelier's places fixed at the root, none by hand. Its test
    moves the copy each frame (a deeper call) and fails without the fix.
  - An idea studied that would cost more than it gives is said so and left (the icon font cut:
    the kit's tables reach every icon), with what was measured.
  - A map's shapes are data the kit makes once (tools/genregions.py, mapshaper keeping shared
    borders, a country across the date line on one side of it), read at compile time only for the
    countries an app names (`regionShapes("OM")`): a static string, nothing linked for the rest.
  - What blocks a thread (a page read with no window) says which thread may ask: a job's, a
    background check's, never the frames'.
  - A promise in the changelog is checked the way the user will rely on it: 0.99.42 said a
    scripted run reads pages, checked only by `webAvailable()`; the page was the kit's own where
    no X server was, and its `webRun` never answered. Its check now reads a page and ends.
  - A bug on a device not here is tried in a browser made to say what that device says: a tablet
    asking for desktop sites says it has no touch screen (no touch points, a fine pointer) -- a
    finger driven by the DevTools protocol in a page of that kind showed no scroll and no keyboard
    (tests/web/touch.js). What the page learns from the input itself (a finger came down) is
    surer than what it is told at its start.
  - A finding an app works around (Jamra's read-only box to choose text, its own long press on a
    row, its own re-ask of the system's look on resume) is the kit's to do: the workaround's
    code is what the kit's call replaces, in the skill's CHANGES.
  - An allocation at rest that only CI sees is the runner's, tried here the runner's way: a
    screen reader's service on (AT-SPI's registry) made 0.99.41 fail as well. The trace says
    where (a malloc tracer, a build with symbols): `=` from a label written in the code takes the
    literal's place, so a node's string is written with `add` into its own room; a tree sent
    again is written over the last one, not copied.
- **What 0.99.42 taught** (keep to it):
  - A bug a person reports is tried as they do it: Retro Navigator driven on the desktop
    (`RETRO_DRIVE`, `retrokit drive`) -- click the Location box, type, Enter -- showed the address
    typed after the one shown, the same on the tablet. Then it is checked where it happened (the
    emulator, tests/drive/address.nim), the way the person does it (a finger, the system's keys).
  - A widget is bound to what it edits, never to a copy made in the frame: `keptCopy(owner,
    value)` where a conversion is needed. A debug build says each place once (`localIds`); a
    shared widget whose callers hand copies keeps its own (`settingCombo`'s kept by its title).
    The root fixed once: under AddressSanitizer such a variable is known by its place in its
    scope, not chased widget by widget as 0.99.40 did.
  - A keyboard's text is read as a keyboard means it: a new line committed is Enter (iOS's
    driver did it; Android's did not), what is composed is settled before an action.
  - A test step that relies on one job's room is split before it runs out (`RETRO_SHARD`): CI's
    tests took four of five and a half hours.
  - An app's list is checked one item at a time, each by a test that fails without the fix
    (test_v09942's scheme fade fails with `themeFade` on, not in a test's own run where it is 0).
    What an app measured and the kit does not do -- six widgets "allocating" at rest -- is said
    as measured (none alone; the app's labels made each frame), not fixed in the dark.
  - A picture made off the screen is the screen's in miniature: right to left it is mirrored in
    itself, a second pass gives its controls the same ids (`ui.occ` put back), what settles a
    frame later settles in it.
  - A label parser is one rule everywhere: "&" before a space is the word in the draw, the width,
    the mnemonic, the plain name, the Mac's and the tray's menus and the translations' keys.
  - What floats over a page in use takes the input as the page does and covers it there, by the
    last frame's place (`beginFloating`): a press, the pointer and a finger's drag under it are its
    own, whatever was drawn first. An app's workaround (`takePan` before the page, a face
    `interact` to catch presses) says which of these the kit left out.
  - A worker's callback is a proc of no closure (what it needs in threadvars): a closure made
    on the worker that holds the job's own closure is let go on both threads, ORC's cycle roots
    of two threads -- test_aichat crashed one run in twelve as it ended, under load. A crash at
    the end of a passing test is run again under load until it is understood.
  - A list item that needs a whole platform's new engine (a web view with no window, on four
    systems) and cannot be checked here goes to the next release's list, said so, not done half.
- **What 0.99.41 taught** (keep to it):
  - A test page in a WebView has a viewport (`width=device-width`) and the field a tap aims at
    fills the view: without one the page is laid out 980 wide and shown whole, and on a small
    screen the tap at the middle lands under the field. What the page saw (its presses, where and
    on what) told it; 0.99.40's reason -- the finger's tool -- was a guess the notes then took
    for a cause. A reason is "likely" until a run shows it.
  - A name with `$` given to `adb shell` is single-quoted for the device's shell too: the device
    runs the line again, and `RetroSessions$Watch` became `RetroSessions`.
  - "In front" for an activity is "started" as much as "has the window's focus": Android 15's and
    16's emulators took the focus before Home's intent came. A check that something arrived counts
    only what came after the act it checks (the start before Home is not Home).
- **What 0.99.39 taught** (keep to it):
  - A control in a size is the plain control inside `withTextStyle`, never a copy of it: the copy
    (the sized `label`) missed what the plain one learned -- its lines kept -- and split its text
    every frame.
  - A piece of text drawn whole must be as wide as the words laid out: the font's own spaces are
    narrower than the layout's whole pixels, and a long piece ends short of what follows. Join
    pieces only while the widths agree, and test at the sizes a reader picks (16, 20 pixels).
  - A look's own face says a state in the newer looks: 3.1's dithering is the Classic look's;
    check a control's states in Harmony and Glass, in a bar and out of one.
  - What never changes is shared, not copied: an object made "anew" from another (`withQuad`) that
    copies a picture of megabytes copies it every frame of a drag and keeps one in every undo
    step. A `ref` held inside (`SmartPx`) and read through procs; no converter -- a converter from
    seq made Nim pick the new `[]` for every seq (`addr s[0]`: "expression has no address").
    A new exported name is one no common module nor tests/harness.nim has: `pixels` (the
    harness's frame) made `photo.pixels` ambiguous in every test that imports both -- `px`, the
    name a layer's pixels already have.
  - A test that checks what the kit keeps on disk follows the kit: the shaders built with it are
    not compiled, so none are kept (test_gpubackends failed two releases on it).
  - On the web the page's thread that waits never reads a message: what it needs from a worker
    meanwhile -- a call, "I am ready" -- comes through shared memory (the thread's box), and every
    browser check has a time limit (a hang said nothing for three hours).
  - An app's frames at rest are checked where CI runs them: a session D-Bus (tools/restallocs.sh
    makes one) changed what Now Playing drew, and made the X11 and Wayland waits list the
    accessibility bus's sockets at each wait (an iterator now, the poll list kept); a closure made in a proc that runs every frame -- even
    in a branch that rarely runs -- gives that proc an environment at every call.
  - `tools/heldblocks.c` and `tools/heldblocks.py` before guessing: what an app still holds and where
    it was made.
- **What 0.99.38 taught** (keep to it):
  - A generated Nim file is checked as Windows compiles it: `ulimit -s 1024` and `nim check
    --os:windows` (Windows gives the compiler 1 MB of stack). A chain of 200 `&` crashed it with
    no word -- 0.99.37 built nothing on Windows (docs/nim-bugs.md 12): pieces in an array joined
    by a `{.compileTime.}` proc instead.
  - Nothing reads the environment each frame on Windows: Nim's `getEnv` and `existsEnv` make a
    wide string at each call. `envSet` / `envIs` (`retroui/envread`) read it in place, or read it
    once and keep it.
  - A proc nested in another that uses its locals is a closure -- made at each call: a helper of
    a control is a template, or a proc that takes what it needs. `if a: s1 else: s2` as an
    argument copies the string: call twice in the two branches.
  - Nim's allocation counters are the process's: a test that counts a frame's lets the kit's own
    threads (Vulkan's early device) end first (`settle()`).
  - A program that ends while a thread is in a driver waits for it (Vulkan's early thread): the
    driver's code torn down under it aborts.
  - A test's own frame loop does what `app` does after each frame (`appFrameDone`) when it checks
    what follows the system -- light and dark, contrast, text size.
  - Where nothing is drawn the frame is the window's colour, opaque; only a view's own place is
    left clear for what lies under the app's picture (`clearGround` for a window that is see-through).
  - A picture of the guide that changes with the date, the disk's room or an animation's phase is
    not a change: keep the pictures whose control changed (tools/shots.nim writes them all).
  - A soak's "held" is found, not guessed: run the app again with the soak's own seed
    (`RETRO_SMOKE_SEED`, printed at its start) and a small LD_PRELOAD shim over malloc, free and
    realloc that keeps the blocks over 256 KB with their backtraces (`backtrace()`, a hash table
    -- a list scanned at each free slowed the app until the random input went elsewhere), dumped
    every minute; `addr2line -f -C -i` on a `--debugger:native -no-pie` build names the owner.
    What a person keeps on purpose -- a copy, the conveyor -- is counted in `heldAccounted`.
  - A nightly job "cancelled" is a failure too: one that ran out of its time ran nothing it had
    not reached. Split it (`RETRO_SHARD`) before it nears its limit, and read the durations.
  - A runner is not this machine: a test that passes here and fails there with the same code
    reads the machine -- its devices (/dev/dri had a card and no render node there: lavapipe
    loaded, 80 MB), its cores, its memory. Make the difference here (a card file in /dev/dri)
    before changing the test.
- **What 0.99.37 taught** (keep to it):
  - Retro Designer's registry is made from the controls' doc comments and parameters, and from
    tools/controlscheck.py's NOT_CONTROLS: after any change to a control or to that list,
    `python3 tools/gendesigner.py` and commit what it wrote (0.99.36's CI
    failed on a doc comment changed after it ran, and every test after that step went unrun).
  - A text command has no alpha: text that fades is its colour mixed with what is under it
    (`mixColor(under, c, a)`), given by the caller where it is not the window's.
  - What the kit says in words each frame -- `gpuDescription`, a stopwatch's time, a label of
    numbers -- is made once and kept, made again only when what it says changes (`lent string`;
    `keptText(key, body)` passed straight to the control: `let s = keptText(...)` is a copy).
  - A colour never overshoots: a spring under 1's damping, `cvBack`, `cvElastic` take a colour
    past its end -- a flash. Positions and sizes may (`colorAnimation`).
  - Motion's time on Android is the refresh the frame was begun by (the last vsync's, within a
    refresh and a half), not the time its code started: a frame begun late still moves to its
    beat. A move's judder is its speed times its frame's time off a refresh.
  - A frame's wall time is not its thread's: the thread's own processor time
    (`CLOCK_THREAD_CPUTIME_ID`) tells the time it did not run -- the system's or a wait's, not the
    app's to cut.
  - Before adding a function to uirelays' glue, look for one: `uirelays_vsync_last_ns` was there
    since 0.99.26 (uirelays stays as it is unless it must change).
  - A shape that stays (drawn the same in frames that follow) is drawn again from its tiles kept
    in the colour atlas, not made a mask on the CPU.
  - A const named as its module (`d3dBuilt` in d3dbuilt.nim) is the module's name to Nim: the
    table is `builtDxbc`. Compiled bytes carried by the kit are taken only for the very source
    they were made from (its FNV-1a with the target), and their maker's check (`--check`) reads
    the sources' hashes, needing no compiler.
  - DXBC from Wine's compiler (vkd3d-shader's) carries the checksum Windows checks: verify it
    (the DXBC MD5 variant) before trusting a new compiler's blobs.
  - A pass's small textures (the glass's blur, made by the GPU's passes from the frame) hold R,
    G, B, A as the shader reads them -- `.r` red --; the kit's uploaded pictures are blue first.
    A shader that treats one channel apart (a lens's dispersion) is checked against the CPU's
    pixels on every language, Direct3D's under Wine too.
  - A check that waits for something to change in an app at rest keeps frames coming
    (`wakeIn`): at rest the app waits for input, and what it reads (the Mac's appearance, every
    5 s) is only drawn by the frame after it. On an emulator, type into a page's field once the
    page said it loaded and the keyboard is up (`dumpsys input_method`'s mInputShown).
  - Before Android 15 a window is laid beside a camera's cutout in landscape: no safe margin is
    the system keeping it clear, not the kit forgetting it.
  - A pass asked for must be asked whole: `a and b and c` of `canPass` asks only up to the first
    false -- three frames to make the glass's three passes. Ask each, then join them. A pipeline
    made on a thread goes into the shared cache (Vulkan allows it); the cache is written only once
    the thread is done, and the thread is joined before the device is stopped or forgotten.
  - An `importc` variable is declared at a module's top (inside `when` is fine), never in a proc:
    there Nim makes it a C local of that name, nil, and nothing warns (docs/nim-bugs.md 11).
    0.99.35's `kCFPreferencesAnyApplication` in `systemDarkMode` crashed every macOS app at its
    start for two releases; CI's smoke run said so and the benchmark's macOS job stayed green
    with no numbers -- read a job's log when it is green with nothing in it.
  - A buffer the frame is drawn in is let go of only between frames, after the presenting
    thread is done with it (`presentWait`), and a new one is drawn whole; a driver gives back
    what it lent only where it can lend another and the screen keeps the picture (X11's shared
    memory; Windows' and macOS' bitmaps show the window).
  - A text made each frame for what changes each frame is written into a kept one
    (`joinText`): a ring of them, started again each frame, so each call keeps its own room; a
    ring that only turns warms one slot a frame, allocating for 32 frames.
  - A budget is measured where it is held: the runners' numbers from their logs (`gh api
    repos/OWNER/REPO/actions/jobs/ID/logs`), each system its own -- Windows' driver allocates a
    few times a frame where Linux allocates none.
- **What 0.99.36 taught** (keep to it):
  - A shape covered by the GPU's shader gives the CPU's pixels when the shader computes what the
    raster computes: each edge's part in the pixel's row, the area right of it in the pixel (an
    integral, not a sample), what lies left of the tile carried per row -- every row of a closed
    outline sums to nothing, so a tile needs only its own edges and that carry. Check it against
    the CPU on every language the shader is made in (OpenGL, `RETRO_GLES2=1`, Vulkan).
  - A loop in a shader that taps a texture taps at level 0 (`TAP`, `textureLod`; `texture` only
    under `RETRO_GLES2`) and is not unrolled: Direct3D's compiler and OpenGL ES 2 both.
  - Data in the colour atlas is read raw (its bytes as they lie, B G R A of a `uint32`): two bytes
    a number, the nearest texel, never a filtered one.
  - A shape drawn without its mask kept (strips, covered by the GPU) is noted (`noteSeen`): drawn
    again, it is made a mask and kept -- a shape that stays costs nothing after its second frame.
  - A part that changes only with the clock is drawn again alone (`timedPart`), its commands put
    back in place; the app's frames still come, but four times a second, not sixty.
  - Android 16 sends Back to the newest callback of the focused window: a view laid in the app's
    own window (under the app's picture) never registers one -- it would take every Back gesture
    for good. Back stays the app's there, as the key always was.
  - A view that takes the keyboard for a box round another (a page's root) gives it to the view in
    it first (`FOCUS_AFTER_DESCENDANTS`), or the box keeps the focus and the page gets no keys.
  - What an app holds on purpose is counted once a document, not once a window: Window > New
    Window shares the document, and the soak's count half way in was 50 MB short.
  - A check of a real program waits for what it looks for (a file beside it, the first frame), not
    a fixed time: kitty's first frame came after 2.5 s on CI.
  - The kit's lazy work in a frame -- a font unpacked and read at its first use, a hook at the
    frame's start -- is timed and named as the kit's: a stretch of "the app's own code" holds only
    the app's. A symbol only FreeSerif has (✓) unpacks FreeSerif the first time it is drawn.
  - Medians of different sets do not add up: a split of a time is taken on the same samples
    (input to the frame given, given to the glass -- for the same inputs).
  - Vulkan's VK_SUBOPTIMAL_KHR still shows: the swapchain is made again only when the surface's
    size or transform changed (a refresh rate's change said it on a Maleoon), and the span says why.
- **What 0.99.35 taught** (keep to it):
  - Two things drawn over one another in a mask's corner are each rounded by the GPU, the one under
    showing at the edge: a fill under a picture is cut to the picture's edge instead -- only under
    an opaque one (`opaque`, 565, ETC2), where nothing of it showed; a pixel's inset left a halo
    where the arc turns down the side.
  - A primitive drawn by the shader from a few numbers gives the CPU's pixels the GPU would: the
    radius quantized as the GPU takes it (`circleOf`'s sixteenths), the same cover each. One
    command for many (`discs`) is checked against the same drawn one by one, pixel for pixel.
  - Text that is taller than its place is clipped to it: a title's line box reached five pixels
    into the page, and no page under a window's own caption moved its pixels when scrolled.
    `flatMiss` names what was under a view that was not one colour -- a failing check says it.
  - Asking the system (JNI, a D-Bus call, a WebView) belongs on the kit's thread, its answer kept
    (`keptAsk`), the frame woken only when it changed: never in a frame, never once a frame.
  - A frame's work that falls on a whole second (a reminder at :00 and :30) runs in each frame of
    that second: key it by the period (`epochTime().int div 30`), and loop by index -- `for i, t
    in seq` copies each object.
  - A template's argument is made again at each place the template uses it: a title passed as
    `name & " " & $year` and used twice was two strings a frame (the calendar's allocations at
    rest, test_v09927) -- bind it with `let` first.
  - A page's first frame, each time it is shown, is not a slow frame: the report counts it apart,
    and the speed log says "SLOW TO SHOW" for it.
  - macOS's `NSUserDefaults` keeps what it read when the app started: what the system's settings
    say now comes from `CFPreferencesAppSynchronize` and `CFPreferencesCopyAppValue`. A test that
    changes a system setting puts it back in a `finally` -- and CI's step after a failure too.
  - An emulator is not a phone: Android 30's emulator ended on Vulkan's first frame (its host's
    driver) -- draw it by OpenGL there; never resize an emulator's screen. Every adb call gets a
    timeout, every phase its seconds in the log: a hang said nothing.
  - An archive's folder name is not its file name less ".tar.bz2": CEF's are .tar.xz now -- cut
    at ".tar.".
  - A check that starts a compositor waits for it (sway's output on its IPC), and clears what an
    earlier run left (a stale socket).
  - Each driver's step in CI runs even when one before it failed (`if: always()`): one flake hid
    five checks. A job cut off by its time says nothing of what failed: tests run as a pool
    (`xargs -P`), not in batches waiting for their slowest.
  - kitty's frame edits (`a=f`) send only a frame's changed part; under Xvfb kitty needs
    `+extension GLX`.
- **What 0.99.34 taught** (keep to it):
  - Nim's names are style-insensitive for files too: a module `stripes_effect.nim` and a const
    `stripesEffect` in it clash. A made module's name has no underscore that its contents' names
    could match (`tools/shaders.py --effect` makes `<name>fx.nim`).
  - A tuple with an `openArray` in it does not make C code: take its length, or a `seq`.
  - A tool that clears a folder before it writes into it clears it only on the runs that write:
    `SHOTS_AUDIT` wrote nothing to docs/controls and took its 1072 pictures away. Look at
    `git status` after a tool's run, not only at its output.
  - The guide's pictures are made again with each release that changes a control's drawing
    (`./shots`, then `git status docs/controls`): some had stood since 0.99.20 (the splash box's
    version, Harmony's segmented). Pictures of what moves by the clock (a spinner, a marquee, a
    dashboard's live parts) differ from run to run: run it twice, keep only what changed the
    same way both times.
  - Work done off the frames' thread ends with `interruptWaitEvent()`, not a `wakeIn` the app
    must remember: `runAsRoot`'s worker, `homeWidgetPicture` from a service.
  - A background start (a boot receiver, a tile, a service, a background check) runs the app's
    code without a window: what it calls must not need one. `headlessHooks` names each; the
    tests run them with `setTestMode(true)` (a boot entry written in ~/.config/autostart by a
    test is the user's from then on).
  - `retroapk` reads what an app uses from its C: the umbrella module's C file is
    `@pretroui.nim.c`, not `@m...` -- look for both, or a `homeWidgetPicture` called through it
    is missed.
  - A feed held at its end lets go when the person scrolls: compare where it was scrolled as each
    frame starts with the last frame's, not with where its end is (new rows move the end).
    A frame that moved under the feed (its anchor kept, a jump) asks for nothing (`older`).
  - A control the stack names is a debug build's: `getStackTraceEntries` costs, so only for the
    controls under the mouse while the inspector is shown, and nothing in a release build.
  - A password's text is never written out: the access tree has none (`[protected]`), and
    `frameText` hides one if it had.
  - A rounded mask the shader can round holds one picture or one fill in each corner: the kit's
    own parts keep everything else out of it (a shelf's dim, its progress line, its placeholder
    round themselves). Each mask that is not copies its corners and breaks the GPU's batch --
    a page of posters was 40 breaks a frame on an Adreno 610. Count "GPU masks' corners
    copied" in the speed log of a page of rounded pictures.
  - A drawing primitive the shader draws from a few numbers (a disc: its middle and radius)
    writes only what finds them -- its box --, not the polygon the CPU would fill: a dot matrix
    wrote and hashed a dozen points a dot. A cache of a shape's answer is keyed by the shape
    where it is relative to itself, not where it is on the screen: a moving card was a miss
    each frame.
- **What 0.99.33 taught** (keep to it):
  - A proc that gives a `lent` or a `ptr` into a store that grows (a Table, a seq) is a use after
    free the second time it is called in the same call: `f(kept(a), kept(b))` reads `a` from
    where the store was. Each such value lives in a place of its own (`ref`): `keptText`,
    `countUp`. AddressSanitizer found it; the nightly runs it.
  - A shader's sample in a loop takes its level explicitly (`textureLod(..., 0.0)`, `TAP` in
    the shaders that loop): Windows' compiler unrolls a loop to have the neighbours an implicit
    level needs, and on some machines never ends (#15). OpenGL ES 2's own: `RETRO_GLES2`.
    `test_hlslcompile` runs every shader through Windows' compiler on the Windows runner.
  - A name read from a file the kit wrote is read whole, not by words: "Direct3D 12" is two
    words, and the GPU guard never counted its stops.
  - A cache keyed by an object's address is wrong once the object is freed: a new one takes the
    address (Retro Atelier's layer boxes, seen first by the 32-bit run). Key it by an id that is
    never given again (`uidOf`).
  - `int` of a float read from a file is undefined when it is not a number or beyond `int`:
    clamp where the number is read (`rawformats.num`, CFF's reals), not at each use.
  - An engine asked each second makes a frame a second forever; one that says when it changed
    (`webNativeChanged`, `systemRelays.webChanged`, `WebEngineProcs.told`) costs nothing at rest.
  - `suspend` of an engine is a pause for a tab behind; `sleep` lets its page go (`webSuspend`).
    Two procs, or a hidden tab reloads every time it is shown.
  - Measure a web engine's memory by every process of the app and by Pss (a library they all map
    counted once): `tools/webmeasure.nim`. VmRSS summed counts WebKit's libraries in each.
  - A dialog closed with `open = false` keeps what its tuple points at: a window, a book, an
    image. Retro Atelier's `forgetDoc` lets go of an image's, `forgetWin` of a closed window's
    (a book's Export kept its page: 400 MB on CI's soak). A new global that points at one goes
    in there, and `test_photoleaks` opens it.
  - A proc whose result is `lent` takes its first argument's address in C: a call with a converted
    value there (`countUpAt(Id(x))`) does not compile. Hold it in a `let` first (the designer's
    generator does). And run `python3 tools/gendesigner.py` with every control added: the registry
    had stood still since 0.99.19, and `test_designer` found it only when it was made again.
- **What 0.99.32 taught** (keep to it):
  - An app's finding is fixed in the kit, then the app is written again on the kit's call: what an
    app drew by hand twice (a ring, a tile, a meter, a trend) is a control, in every look, light
    and dark, a node a screen reader reads, nothing made at rest -- `test_v09932` draws each in
    each look and counts what a frame makes.
  - `makeId` counts the same seed used again in a frame (two "OK" buttons): an id that must be the
    same at two calls of one frame -- a beat and its pulse, a part's begin and its end -- is made
    once and kept, or a plain hash.
  - A template's optional untyped argument does not work, and a call's block after a named
    argument goes to the parameter after that one: a template with a body has its options
    first and positional (`navPages(page): body`, `surfaceCard(title): body`), the rest in a
    `beginX` / `endX` pair. Two templates of one name whose bodies differ in place: the block is
    checked against the other's typed parameter, and a name it injects is not there.
  - A proc returning `lent` takes its first argument by address: give it a variable, not an
    expression (`let cid = id + 4`), or the C compiler refuses it.
  - Text made each frame is found where the frame makes nothing visible change: a branch of two
    texts (`if a: tUsed else: ""` copies `tUsed`), a tuple taken apart in a `for` (its strings
    copied), a number written into a string -- keep it (`keptText`), index the seq in place, or
    write into a kept buffer. The Glass `rangeBar` and `rimLight` (a closure) made something each
    frame for many releases; a new look on old code finds them.
  - An engine's interface grows by optional procs (nil: it has none) and says what it has
    (`caps`): an app shows only what the engine here can do. A package's engine on Android
    answers the WebView glue's way ("info" and its notes), so the kit reads both alike
    (`webInfoState`).
  - Code built against a library this machine cannot fetch (GeckoView, Mozilla's Maven) is built
    where it can be (CI's `build-dex.sh`), its API names checked against its own docs before it is
    written; what could not be run is said in the release, not claimed.
  - A live value (a sample each second) that glides makes thirty frames a second: left alone, a
    monitor must wake once a sample. The dashboard's parts glide `liveMs(ms)` -- 0, there at
    once, when nobody has been at the app two seconds (`restingMs`); `RETRO_SMOKE=14` on
    `examples/dhakira.nim` counts it.
  - Nim's `Channel` reads its size unlocked while a send grows it: ThreadSanitizer names it the
    first time a thread's channel is used. A worker's channels grow before it starts (admin's
    `roomFor`); a release's test that starts a thread is in the nightly ThreadSanitizer list.
- **What 0.99.27 taught** (keep to it):
  - A control drawn each frame makes nothing at rest: a key of text (`path & "#" & $size`, a
    font's name and a size) is a tuple of a hash and numbers, or written into a kept buffer; a
    list kept in a table is not returned by a proc (that copies it): read it where it is, or keep
    your own until what it comes from changes (a counter such as `fontsChanged`, the text itself
    compared); a line given to a view is written into the view's buffer (`lineView`'s `lineInto`);
    a word compared is compared in place, not cut out. `python3 tools/controlcost.py` says each
    example's allocations a frame at rest; find where they come from by malloc's callers, not by
    guessing.
  - A cost run must make no pictures and remove none (`SHOTS_COST` with `SHOTS_IDLE` and
    `SHOTS_PROBE` in the shots tool's guard): the first run deleted docs/controls/.
  - GStreamer picks a demuxer by rank, not by what is installed: before choosing playbin3 for a
    stream, rank hlsdemux2 (dashdemux2, mssdemux2) over the old one (`gstDemuxersRanked`). A
    stream's leak is measured against `gst-launch-1.0` alone before it is called the kit's.
  - Vulkan's numbers from a driver are not trusted to fit: a uint64 "not known" past int64's
    raised RangeDefect in a frame on a Maleoon 920; take such a value as not told.
  - The first frame shown by the processor while the GPU starts (X11): the GPU is started at the
    next present, which is drawn whole (`gpuStartDue`), and the next frame asked for at once.
- **What 0.99.26 taught** (keep to it):
  - Grep for what the kit already does before adding it: content a finger drags had a lead since
    0.97 (`panAxis`, `PredictMs`); a second one on top drew the drag 74 points ahead (test_latency
    caught it). Feed the old one better data (the system's times, `leadOf`), and never move the
    finger's own place (`ui.mx`): test_canvas2d's finger painting drew past the lift.
  - Read the system's input path before pacing frames: Android hands NativeActivity's input over
    once a refresh (ViewRootImpl batches and resamples it, a Java thread later), so a frame started
    later only makes it older. What helps there: one frame a refresh while something moves (a move
    between two waits for the next) and a moment at the refresh for that refresh's moves.
  - A thread that makes Vulkan's device as the app starts is waited for by a flag, not only the
    lock (the app's thread may take the lock first and make it itself), and the environment the
    loader reads (`VK_LOADER_DRIVERS_SELECT`) is set on the app's thread before and cleared after
    it joined -- `setenv` while another thread reads it is a crash; the all-drivers fallback is
    the app's thread's.
  - Device memory in blocks: images apart from buffers (no `bufferImageGranularity` between
    them), a block the CPU sees mapped once (one memory object cannot be mapped twice), big pieces
    an allocation of their own, one empty block kept a kind. Count before turning it on: the kit's
    frame had 9 allocations (small pictures are in atlases); 4 MB blocks made 3 but set aside 9.2
    MB for 5.4 used -- a phone's driver gives all of a block at once. Off by default.
  - A soak's line through its samples is fooled by what comes and goes (pictures decoded and let
    go of swing 7 MB): hold the floor -- the least of the middle third against the least of the
    last (`tools/scenesoak.py`). Warm-up is the first third; 40 seconds is too short to say.
  - When the system tells when frames were on the glass (VK_GOOGLE_display_timing,
    EGL_ANDROID_get_frame_timestamps) count from there; "input to the screen" ends where the
    frame is handed over, a refresh or two early.

- **What 0.99.25 taught** (keep to it):
  - Read the build before promising a flag: release APKs had thin LTO since 0.97 (`retroapk`'s
    `-d:lto_incremental`); what was missing was the sections left out at the link.
  - Time the part before making its cache: the first frame's glyphs were 11 in 0.08 ms, so no
    glyph atlas on the disk; the UI's face unpacked ahead on the worker measured no quicker on two
    cores (the worker and the window's start share them) and was left.
  - Latency is measured from the system's own time of the input (`Event.time`: X11's server time,
    Wayland's, Android's `AMotionEvent_getEventTime`, all CLOCK_MONOTONIC) -- not from when the kit
    took it; `tools/bench.py --latency` drives X11 through XTest. On Xvfb the GPU's share is
    llvmpipe's and lavapipe's present; a cut that needs vsync is measured on a device first.
  - A drawing change that turns where pixels land (pre-rotation) is proved by breaking its turn
    back on purpose: the golden tests must fail then (94,452 pixels did) -- a test that passes
    either way proves nothing.
  - A swizzled image view cannot be a framebuffer's attachment (the validation layer says so):
    `makeImage` gives a swizzled RGBA view no framebuffer.
  - The screen's rate on Android is the vsyncs' own (Choreographer's times, `uirelays_vsync_hz`),
    not Java's `Display.getRefreshRate()` (an app's override on Android 12) nor the frames' pace (a
    guess: 72 Hz in one run, 100 in the next, 144 on a 120 Hz screen).
  - A GPU cache is named by the device and its driver, not the kit's version: the driver checks
    its own header, a changed shader misses and is made; a version in the name made every update a
    cold start. Read the old-named one once; cap it (2 MB, 4 MB) so old entries cannot pile up.
  - A per-tile test against a list of rectangles is marked once, not looped (`scrollBlock`): 4,000
    tiles at 2560 x 1600 times what is drawn over a view was 4 to 5 ms of a tablet's scroll frame.
  - Name every part of a frame that can take time: the report's "in none of its parts" and a
    frame's own work beside "app" alone are where to add a span (Vulkan's start, the rest's trims).

- **What 0.99.24 taught** (keep to it):
  - Measure before believing the docs' tables: the GPUI Fast scenes' allocations (494 a frame)
    and Lottie's pixels sent (480,000) were 0.99.4's and 0.99.5's; both were 0 already. Run the
    bench on the tree first (CPU, Vulkan, OpenGL), keep the numbers, compare at the end
    (`tools/bench.py --compare vX`); a docs table carries the version it was measured in.
  - A speed-up of a drawing loop keeps its values: build the same drawing with and without the
    change (or against the last tag's sources, `--path:../retroui/src`) and compare the frames
    byte for byte; the SIMD kernels against their plain loop in a test (`test_v09924`).
  - Profile before writing SIMD: callgrind (`valgrind --tool=callgrind`, `callgrind_control -d`
    while it runs) names the line. The turned sprites were half upright scaled ones in another
    loop; 16-bit lanes measured no faster than 32-bit here -- the gathers cost, not the sums.
  - What is unpacked at the start stays: gdb's `rbreak unpackBytes` with `bt` named who
    unpacked FreeSans (its line height, at gfx's init). A number a table can hold is not a reason
    to unpack a font.
  - A Vulkan test that draws starts with `fakeDriver()` and `startApp` (test_vkpixels'),
    else the GPU is never tried.
  - A buffer older than the last frame keeps the kept frame's path: drawing what changed since
    straight into it was tried and `test_gpuparts` found 10 pixels apart at age 2 (not found
    why). Run the suite's GPU tests on any change to `gpuPresent`'s choice of path.

- **What 0.99.23 taught** (keep to it):
  - A sheet's or a list's answer is -1 at rest, and an empty list's `high` is -1 too: compare
    with a last item only when the answer is >= 0. A dialog open at an app's start is caught by
    the driver's `nodialog` -- `tools/restallocs.sh` runs it.
  - A field added to a type the C backends read (`Batch`: d3d11, d3d12, metal) goes where the C
    struct has padding, or it changes their layout: `Batch.inst` sits after `linear`.
  - Every `RETRO_*` switch the kit reads has a proc in `switches.nim` (`test_switches` checks):
    `RETRO_ETC2`, `RETRO_DMABUF_VIDEO`, `RETRO_INSTANCING` were added late.
  - `defined(linux)` is true for the web build too (emscripten, `--os:linux`): what needs
    GStreamer's Linux says `defined(linux) and not androidApp and not defined(wasm)` --
    `videotexture`'s dma-buf code broke Windows and the web until `nim check` on each said so.
  - A release's test does not check that the version is that release's: the next one fails it
    (test_v09920 checks the version is said alike everywhere).
  - A rate measured from the frames is a guess: say so, keep the first for what it judges, and
    say a change only when the system reports one.
  - Instancing was built at the user's word after being measured small: on lavapipe the GPU's
    drawing took 1.04 ms where it took 1.40, on llvmpipe the same -- the driver's vertex work is
    most of it there. Give the numbers either way.
  - What cannot run here (a phone's Vulkan ETC2, a VA-API decoder's dma-bufs) goes into a check
    that runs where it can -- the device check, the live check -- and says PASS, FAIL or SKIP
    there; BUILDING.md has the commands. Say it was not run, never that it works.

- **What 0.99.22 taught** (keep to it):
  - `for x in aSeq` and `for k, v in aTable` copy each element that holds a seq or a string when
    Nim cannot prove the loop changes nothing (an app's frame calls anything): `mitems`, `mpairs`,
    or an index and `addr`.
  - A closure's room is made at the proc's start even when it returns before reaching it: a cache
    lookup is a template in the caller (`atlasOr(atlas, key, make)`), the closure in a proc of its
    own called only on a miss.
  - `algorithm.sort` makes a buffer for its merge each call: a list sorted each frame is sorted in
    place (gfx's `sortInPlace`, Task Manager's `sortShown`).
  - Strokes and outlines are written into kept lists (`strokeInto`, `polysKept`, `contKept`), a
    count returned and `toOpenArray(0, n - 1)` passed on; a stroker's helpers are templates or
    procs taking what they read, not nested procs.
  - A shape the GPU cannot draw as one -- a gradient's, an even-odd one, a clipped group -- does
    not make the whole canvas a picture: it is painted alone, as big as its box, and kept while it
    hashes the same (canvas2d's islands). Isolating is exact only for source-over: anything that
    reads or clears what is under it keeps the canvas whole.
  - A value read every frame that the disk answers at once on a local file system is answered in
    place (`stat`, `statvfs`); a network file system (NFS, SMB, FUSE, 9p) still on a thread --
    `/proc/self/mounts` says which, read again only when it changed.
  - A format that is only read is checked by its whole magic (KTX's 12 bytes): a test that loads
    the file is what found `loadPicture` comparing 7 of its 8.
  - A block at the top of a test that sets `view` to a proc reading the block's `let`s leaves it
    pointing at what the block's end destroyed: set `view` again before the block ends.
  - Measure before building: instancing was dropped when bunnymark showed its vertices' making and
    sending were 0.3 ms of the 4.1 ms the GPU's draw took; CPU drawing in bands was already there.
- **What 0.99.18's CI and sanitizers taught** (keep to it):
  - A float in a cache's key is hashed with `hashF` (gfx): Nim's `hash(float)` keeps the low 32
    bits on a 32-bit system (WebAssembly), where 10, 20 and 40 hash alike -- a cache keyed so
    takes one for another, or makes them again each frame.
  - Room a worker thread keeps in a `{.threadvar.}` (a glyph's points, a decoder's rows) is let go
    when the thread ends: `onThreadDestruction(aProcOfItsOwn)` once a thread, behind a threadvar
    flag. Never a closure written in the hot proc -- it is made at each call (23 allocations a
    frame in `test_noalloc`'s text scene).
  - A proc that hands `addr result` to C (libcurl's callbacks) and later replaces `result` calls
    `reset(result)` first: Nim takes `result = x` for its first write and destroys nothing.
  - A test's server stopped in an exit proc is the closure's own (`proc stopAtExit(p: Process)`):
    a global is freed before the exit procs run.
  - C that gcc 14 and 15 refuse: a C array type (`jmp_buf`) importc'd as an object is
    `{.bycopy.}` and passed as it is, never `addr`/`var`.
  - A test that times or counts a cache keeps the machine's memory out (`pretendMemoryPressure`):
    a runner short of memory lets caches go; a time limit allows a runner running every test
    three times over (twice what one run takes).
  - The web checks use Playwright's own Chromium (`channel: "chromium"`), held at the version the
    kit is checked with; the Mac's live check asks for Metal (`RETRO_GPU=1`); Metal keeps no
    pipeline archive in the Simulator or a virtual machine (`archiveAllowed`).
  - An app in a folder of its own under examples/ (`examples/NAME/NAME.nim`, its own
    `config.nims` giving `../../src`) is checked by `tools/examplescheck.sh` like the others.
    0.99.52: Ramsa TV and Now Playing have repositories of their own (as Qaws and Jamra), and left
    `examples/`: an app that is released from its own repository is linked from the README, never
    copied here again. Every file of the repository is MIT but the fonts.
- **The kit's calls into the system are spans** (0.99.15): every Java call (`javaRaw`) and glue
  call is "system: NAME" in the frame report; one that ends between frames is the next frame's,
  before it (`at` below 0). A new call that waits for another thread goes through `offFrame`
  with a name. 0.99.16: every `systemCall` too (`systemCallSpan`, set by frameprof). 0.99.17: a
  call that only hands work over (`haptic`) or that answers from its last answer (`powerSavingNow`)
  goes off the frame on Android; the speed log counts a call inside another once, under it.
- **Android: Java asked only when it has something** (0.99.16): a poll an app may ask every frame
  (`notificationActions`, `sharedIn`, `takeLink`, `storeEvent`, `onGlue`, a media session's keys)
  asks through `askJava(asked)` -- Java when its count of things kept for the app moved
  (`SystemRelays.javaPosted`, bumped by `nativeWake`), at the start and every 5 s. Java code that
  keeps something for the native side calls `RetroActivity.posted()` after. A poll that hands out
  one item a call resets its `JavaAsked` after a non-empty answer. classes.dex is built against an
  android.jar of API 33 or later (`ANDROID_JAR=... sh tools/android/build_dex.sh`).
- **A C header the kit compiles (`simdkit.h`, `simdkern.h`) changed: build with `-f`** -- Nim does
  not see the header change and keeps the old object (a benchmark of the old code). Its kernels
  give the plain loop's very bytes, with AVX2 and without (`tests/test_simdkit.nim`); an AVX2
  version is a `target("avx2")` function picked at run time (`ruk_has_avx2`), never a raised
  baseline -- x86-64-v2 or armv8.2-a would stop old computers and Cortex-A53 phones.
- **Animations ask for frames only where they are seen** (0.97): `wakeInShown(rect, ms, "what")`
  -- a spinner scrolled out of view asks for none, and the inspector names what asked
  (`wakeWhat`). `tests/test_idle.nim` draws every example of the guide and fails one that asks
  for frames at rest that is not in its list of things that move.
- **No file read, no download started, no slow work in a frame**: `RETRO_STRICT=1` says each one
  (`strictIo` in `loadPicture`, `listFolder`, `fetchNow`) and each frame over 8 ms. Pictures go
  through `retroui/picture` or `pictureAsync`.
- **A kernel is tested against its plain loop, and measured before it stays** (0.98): every
  kernel in `simdkit.h` has a block in `tests/test_simdkit.nim` that runs it against the plain
  Nim it stands for -- every length, the edge values (all 256 alphas; a WebP loop filter's
  sharp and smooth planes) -- and a value proven for all inputs is proven by trying all of them
  (the YUV conversion's 16-bit form, the reciprocal table of `ruk_unpremul_row`). A kernel that
  does not lower the instructions in Callgrind (`valgrind --tool=callgrind`, `callgrind_annotate`)
  goes out again; a reordering that changes a result (a float prefix sum) is not one. Kernels
  are written once with the kit's own vectors (`ruk_s8`, `ruk_i4`, `RUK_SH16`) -- SSE2, NEON and
  SIMD128 alike -- and an SSE2 form only where the vectors cannot say it (`_mm_mulhi_epu16`,
  `_mm_sad_epu8`), the plain loop beside it.
- **A wait in an app is a flow** (0.98): a question, a file picked, the screen lock, a purchase,
  a permission, a sign-in, an update, a download -- `retroui/flows` and `retroui/flowkit`
  (`keepChanges`, `unlocked`, `bought`, `allowed`, `signedIn`, `updateFound`, `fetchedUpdate`,
  `downloaded`), not a flag kept across frames. A new wait of the kit gets its flow step there.
- **Every reader of outside bytes is a fuzz target** (0.98: `gif`, `lottie`): a new reader goes
  in `tests/fuzz/targets.nim`'s `fuzzTargets` with a seed in `tests/fuzz/makeseeds.nim`; what
  the fuzzer finds is kept in tests/data/fuzz, named for its target (`lottie-notalist.bin`;
  `tests/test_v091.nim` reads it again). A JSON reader iterates with `getElems` -- `items` on a node that is not a list is a
  crash in a release build.
- **Touch tours after a layout change** (0.98): `sh tests/drive/run.sh` with Xvfb, then
  `build/drive/tour --touch` on the apps with menus -- a menu and a control under it closer
  than 8 points is a finding.
- **No console program on Windows for the kit's own work:** a program
  started there opens a window of its own (curl did, for every download).
  Use Windows' own API (WinHTTP: `httpRequest`, `winDownload`), and where a
  program must be started, `poDaemon` (`CREATE_NO_WINDOW`).
- **No proc nested in a proc that `parallelFor` or `parallelRows` runs**
  (a helper inside the worker's closure): ORC crashed on it (SIGSEGV in
  `lineBox`). Use a template there, or a top-level proc.
- **A table made the first time it is read, and read by `parallelFor`'s
  pieces, is made under a lock** with an atomic flag that says it is
  ready (`ensureTables`, `ensurePrintTable` in `retroui/photoinks`), and
  made before the cores read it where that can be: each core made
  `printedFast`'s table over the others' and read one freed under it
  (Overprint Preview stopped Retro Atelier).
- **`for k, x in seqOfSeqs`** copies each inner seq: in a loop over
  pixels that is a copy a pixel (`astroStack` took minutes). Index it
  (`frames[k][i]`).
- **A signal's value is `.value`**, never `s[]`: a `Signal` is a ref, and
  `s[]` is Nim's own dereference, which wins over a `[]` of ours.
- **Retro Atelier's newer commands are in their own modules**, included by
  `examples/photo.nim` with forward declarations there:
  `photo/extras` (HDR, range and compound masks) chains to
  `photo/filemore` (the file and photo commands), then `photo/aimore` (the
  generative edits); `photo/vectormore` has the drawing tools 19..71 (their
  events through `moreVectorEvents`), `photo/objectmore` the path and type
  commands, `photo/layoutextra` the layout program's. A variable a menu
  reads (in `photo/pscc`, included before them) is declared in
  `photo.nim`, or read through a forward-declared proc
  (`imageAssetsOn`). The engine they use is the kit's
  (`retroui/photomore`).
- **A new command of Retro Atelier is run once by `test_atelierextras`**
  (every `of "..."` in those modules' command procs): give one that
  opens a file picker or waits nothing it would do without a document.
- **Wrapping a paragraph:** a word at a time with `LineMeter` (`paragraph`,
  `wrapLines`), never `textWidth(line & " " & word)` for each word -- that
  measures each line again for every word it gets.
- **Reading a file a user chose, or one walked:** a device, a pipe or a
  socket (`specialFile`, `FileItem.special`) is never opened to be read --
  a FIFO waits for ever, `/dev/zero` never ends. The file jobs (copy, move,
  zip) leave one as it is and say so; a viewer shows it and reads nothing.
- **What comes from outside is opened safely** (0.89): a link from a page, a message or a
  document goes through `openLink` (`linkIsSafe`: web, mail, phone and map links, and the
  app's own schemes in `trustedSchemes`), never `openUrl` -- a `javascript:`, a `file:`, a
  share or another program's scheme is refused; an archive's entry is written only where
  `staysInside` says (no `..`, no link on the way out); a temporary folder of the kit's is
  `privateTempDir(name)` (the user's alone, 0700, a link or someone else's in its place
  passed by), never `getTempDir() / name`; a connection is TLS-checked as `netconn` does.
- **A file's colour tags:** the system's first -- read with the listing on
  its worker (`systemTags`: one more question of the disk), written with
  `setFileTags`, which keeps any tag of the user's own --, and the kit's
  list kept with them (`noteFileTags`, on the window's thread only), so
  Windows, phones and `taggedFiles` have them; a rename or a move in the kit
  carries the list along (`moveFileTags`). A checksum of a whole file is a
  `FileHashJob` (its own thread; a piece a frame on the web), never the
  window's thread -- and `cancel` one not finished before letting it go.
- **A big file opened:** hold it once. Free the bytes read once they are
  decoded, give a decoded buffer to its owner (`move`, a `sink`
  parameter -- a parameter a nested proc reads is copied whole into its
  closure otherwise), and decode only what is used (`readPsd`'s
  `merged`, `layerPixels`).
- **Nim's leaks** in three shapes, worked around in the kit (the first Nim 2.2's alone, fixed in
  2.4.4 -- the kit's code keeps its form): `return x` after `result` was already set, `return nil`
  too (write `result = x; return`, or keep the value in a local until it is whole); `x = y`
  after `x` was filled in a loop or a branch -- a `var x: T` declared
  without a value, and `result` too (give `x` a value where it is
  declared, `result` one at the proc's start; `python3
  tools/writecheck.py` finds every one and must say 0); a call that may raise
  whose result goes into a field (into a `let` first, then the field). And
  where a reader fills `result` and then raises (a damaged file), a caller
  that reads into a variable it already has keeps the half: read into a
  variable of the reader's own, then `result = move` it (`readGltf`); a
  string `result` set before a `raise` is never freed; Nim's base64
  `decode` raising on a wrong letter leaks, so the kit uses
  `codec.unbase64`.
- **JSON from outside, a table's lists:** walk a JSON list or object with
  `getElems` / `getFields` (`items` and `pairs` on a node that is missing
  or of another kind stop the program); walk a table's seq in place
  (`for x in t[k]`) only when nothing in the loop adds to the table or
  takes from it -- it moves its entries, and the loop reads where the seq
  no longer is (Retro Files' folder tree stopped so: walk a copy).
- **Nim's `unicode.strip`** cuts the last letter of a line ending in a
  letter whose last byte is 0x85 or 0xA0 (Thai ภ, †, a Chinese character in
  32: `docs/nim-bugs.md`), and it is the `strip` a module that imports
  `std/unicode` whole calls. A module that strips imports `std/unicode
  except strip` (strutils' `strip` then); `tests/test_hardening.nim`
  (`noRuneStrip`) keeps it so.
- **The focus ring** is the kit's, drawn once at the frame's end round the
  rectangle `interact` (or `tabStop`, `focusAt`) was given, while
  `ui.focusCues` is on (Tab, F6, the arrows; a click turns it off). A new
  control draws none itself. One whose `interact` takes a part of it only
  (a list beside its scroll bar) calls `if hit.focused: focusFrame(r)`
  with its whole rectangle; a text box of a new kind sets `ui.editsText`
  when focused, so its arrows bring no ring.
- **A control's ids:** a widget calls `idOf` once and uses that id for
  `interact`, its keys and its reader's node (a second `idOf` of the same
  label is another id: the node would not be the widget's --
  `oneIdPerWidget`). A widget with more than one stop of Tab (a range's
  two ends) registers each (`interact` with an empty rectangle, or
  `tabStop`). Reader nodes take the focus when Tab stops at them: the kit
  marks them at the frame's end from the stops; a control acting on Enter
  sets `ui.takesEnter` (`enterIsClaimed`). Tool buttons are a run, one
  stop (`toolRun` in widgets: the first button's stop, `first = false` so
  a window does not start there); a container of the kit that is a part
  of the window (a pane, a docked panel, an MDI window, a tool bar) is an
  `area` for F6 (`beginArea`/`endArea` round its content).
- **The first frame:** what it can do without waits for `framesShown() >
  0`; data the kit carries packed is unpacked on a thread (`unpacking`:
  `unpackSoon`, then `unpacked` where it is needed); tables made once go
  in a `const` (built with the program) or are made when first needed --
  not at a module's start.

- **Voice:** comments, docs and messages in the repository speak as the
  developer, Sultan Al Isaiee, to his users and developers: plain, short
  sentences. Never as an assistant or a test machine ("tested here", "on
  this machine", "I could not"). (0.99.61) The same for every app made with the
  kit, its comments, changelog, commit messages and log lines: rule 13 of the skill. Keep the
  rule there when the skill is rewritten.
- **Doc comments:** every exported proc, template, macro, type, field and
  constant has one (what it does, parameters and defaults, what it
  returns). `nimble docs` must build without warnings. A new control goes
  into `docs/controls.md` (`tools/controlscheck.py` fails otherwise) with
  its example in `tools/shots.nim`, and into the list of `tests/test_inks.nim`
  (0.99.46: its words read on every surface, in every look).
- **Keep these up to date with every change** to the API, the build or
  the behaviour: `skills/retroui/` (how to build apps with the kit, 0.99.15: `SKILL.md` under 15
  KB -- the rules, a first app, three recipes and the table of which reference to read;
  `references/*.md` by topic -- controls, async, animation-games, looks, device, packaging,
  performance, troubleshooting, nim-rules --, each ending with a "Common mistakes" table
  (mistake | what happens | fix) and itself in five lines; `CHANGES.md`, what changed for app
  writers, newest first; the copy for an assistant's account is the folder zipped as `retroui.skill`), this file, `README.md` (the start page: short, no version numbers), `docs/manual/` (0.99.47: the
  README's long parts, a page a subject; a new test's line in `safety-and-tests.md`), `docs/everyday.md`
  (an everyday call; `tests/test_everyday.nim` uses each), `docs/modules.md` (a new module), `CHANGELOG.md` (the top section),
  `BUILDING.md` (builds), `docs/controls.md` (controls), `docs/hig.md`
  (behaviour the guidelines cover), `docs/syntax.md`
  (when the syntax or what a form draws changes: run
  `sh tools/syntaxshots/make.sh`), `tutorials/` (when what a lesson uses
  changes: `nimble tutorials`), `docs/designer.md` (Retro Designer),
  `docs/customizing.md` (a new option that changes a control's look, a
  new building block for controls), `llms.txt`, `examples/README.md` (a new example, or one whose look or
  purpose changed: its section and its picture -- `sh
  tools/exampleshots.sh NAME` for those the README has no picture of). A
  new or changed control: `python3 tools/gendesigner.py`
  too, and `tests/test_designer.nim` must still pass (every control of the
  Widget Box dropped into one app has to compile).
- **The built-in fonts** are GNU FreeFont 0412 alone -- FreeSans, FreeSerif,
  FreeMono, four styles each -- cut by `tools/genfreefont.py`; letters added
  since (Vietnamese, Thai) come with `--add` from any FreeFont release, the
  rest of each face kept as it is: a newer release cut whole is bigger for
  the same letters. FreeSans's Arabic is RetroSans's (Sultan's own, drawn to
  FreeSans; GPL 3 with the font exception, as FreeFont): `genfreefont.py
  --arabic DIR` merges the Arabic of the RetroSans release he gives (its
  `fonts/` folder) into the four FreeSans faces, their Latin and metrics kept
  -- never edit those glyphs here. Suhar App is gone (0.95): no Suhar file,
  test font or tool comes back; `ufSuhar` and `fSuhar...` are gone too (0.99.20),
  and `TextStyle.read` / `light` draw in the UI's font.
  An app's font is the system's (`ufSystem`, 0.92: read by `startApp`
  through `platform.readSystemFont` -- Segoe UI, San Francisco, the Linux
  desktop's, Android's fonts.xml), FreeSans where none can be read; the
  letters a font lacks come from FreeSans in the same style (Arabic:
  `arabicSource`; FreeSerif's in serif text), then FreeFont (`chainOf`). Tests, the guide's pictures and every tool build with
  `-d:retroNoSystemFont` (tests/config.nims, tools/config.nims; headless
  sets `systemFontOff`): a picture never depends on the machine's fonts.
  A face with its own Arabic tables (FreeSans, a font from a file:
  `shapesOwnArabic`) is shaped by `otshape` in `typeset.build`; FreeSerif
  and FreeMono keep the kit's presentation forms. Tests about FreeSans's own metrics
  choose it (`setUiFont(ufSans)`) first.
- **Looks:** the Windows 3.1 look and the UI's font drawn in gray (its heights
  on whole pixels, its strokes as the font has them; "Sharp" text is an
  option); the title bars the kit draws have Windows 95's minimize,
  maximize and close buttons (`captionButtons`, 3.1's two a setting away):
  a new title bar draws its buttons with `captionButton` and `captionMark`.
  Check a change by looking at a screenshot. In Glass, Gloss and Harmony a
  panel that scrolls fades its edges (`scrollFade`) when `fadingEdges()`;
  a scrolling control of your own does the same. A canvas tool that takes
  the press before the usual tools sees the button go up in
  `PhotoEvent.released` (0.92: it was never set); still finish on
  `ev.released or not ui.mouseDown` too. In the phone looks (0.93) a
  surface has no line round it -- shadows (`liftedFace`) --, the focus
  ring is outside the control, apart from it (`focusHalo`: a control
  that draws its own sets `ringDrawn`, so the window's is not drawn
  over it), a shadow is one shape (`softRoundRect`, `hollow` under what
  covers it) where rings were; a new control of the phone looks takes
  these and `MobileStyle`'s tokens, not hairlines of its own. A control
  that changes over a movement asks `motionMs()` (0: at once). A
  scheme the user or the system changes cross-fades (`fadeToTheme`);
  `ui.theme = t` stays at once, so tests and pictures that set it are
  exact. A new control of the newer looks (0.94) times its movement by
  `motionFor(kind)`, not a number of its own; draws its shadows with
  `elevation`, a press with `pressShape` and `pressLight` (Gloss
  too, 0.95: what the newer looks get, Gloss gets in its own shapes), a pill in a
  box with `pillRadius`, a changing number with `drawTabular`, a picture
  with `pictureEdge`. A control that takes the focus keeps the audit's
  rules (docs/desktop-audit.md): a name (a tip on an icon alone), its
  tooltip for the keys too (`ui.keyTip`), the look's ring (`focusHalo`),
  never its own.
- **Agents:** a control whose use an AI agent must not do alone (delete,
  pay, send) is marked `agentConfirm` in the kit's own apps and examples
  too; a value never to be read, `agentSecret`; the driver honours them
  (`retroui/drive`'s `needsPerson`).
- **The same everywhere:** behaviour and looks must match on Windows,
  macOS, Linux/BSD and Android; platform conventions (Cmd on macOS) go in
  the drivers, not in the app code. A frame relay added to `FrameRelays`
  (as `setResizable`) is filled in every desktop driver that can, and the
  ones that cannot are named in its doc comment.
- **Android: an app or a program in Termux.** Nim builds both with
  `--os:android`. `androidApp` (`uirelays/target`) is an APK (the
  activity, JNI, the app's folders); `androidShell` is a program run in
  Termux (X11 on Termux:X11, files and services as on Linux). Use
  `androidApp` for anything of the activity's; `defined(android)` only
  for what Android's libc and system are either way (bionic's malloc,
  /system/fonts, /storage). An APK, an iOS app and a web page have no
  command line: Nim's `paramCount`, `paramStr` and `commandLineParams`
  raise there, so apps and modules ask `appArguments()` (none there);
  `tests/test_hardening.nim` fails on any other use (Retro Files closed
  at its start as an APK because of one).
- **A driver's C and Objective-C build on their own**: the uirelays tests
  compile `cocoa_backend.m` (and others) as plain C, without Nim. What such
  a file calls in Nim gets a weak stand-in there
  (`__attribute__((weak)) void cocoa_accessListen(void) {}`); the Nim
  side's `exportc` proc takes its place when the program is linked.
- **uirelays** (`src/retroui/uirelays`): generic, in upstream's style, no
  Retro names or app logic (the X11 driver's `x11EventHook`, `x11Display`,
  `x11Window`, `x11Wake` are generic too: what any program that manages
  windows needs; Retro Desktop is one). It is the same code as the `uirelays` branch:
  after changing it, `sh tools/uirelays.sh push "message"`; `sh
  tools/uirelays.sh merge` brings upstream's new commits (nim-lang/uirelays
  master) into the branch, then `pull`. It stays inside the package (no
  separate nimble dependency) until upstream has the branch's work.
- **A frame that changes nothing takes no memory**: no string, seq or
  closure made in the drawing of a control (buffers kept from frame to
  frame, `idOfLabel` instead of `idOf(a & b)`, templates instead of nested
  procs, `swap` a widget's state out and back). `tests/bench.nim` with
  `-d:nimAllocStats` counts them (0 in the gallery's frames).
- **No dependencies to install:** link only what every system has
  (libc; Windows' system DLLs); load anything else at run time and work
  without it.
- **A RETRO_ setting has its code's way** (0.99.4): a new one comes with a proc or a documented
  variable that does the same from the app's code, named beside it in BUILDING.md's table of
  every `RETRO_` setting.
- **A changed rule is said** (0.99.4): what changes how an existing app behaves is said where it
  shows -- a deprecated proc, a line on stderr in a debug build with the app's line in it (as
  `pressWarnings`, `oldPressAsked`, the scroll feel's note), or the inspector's overlay -- and in
  the changelog's "What changed for app code".
- **The kit's controls cover no one's presses** (0.99.4): across the tests a debug build says no
  cover from the kit's own files (`pressWarnings`): a part is a part (asked before, or `whole`
  after it), a container's own over its content is said again (`hitOnTop`), a meant cover is in
  `covering`. 0.99.17: the line says both places (x,y wxh) -- a scroll bar over a window's size
  grip shared one; two parts in one place are one too many.
- **Credits:** the About boxes credit only Sultan Al Isaiee
  (`RetroCredit`). Commits are authored by him; an AI that helped is
  named in a `Co-Authored-By:` line, and that is all: no link to the
  session it worked in, in a commit or anywhere in the repository.
- **Never commit** private fonts (Helvetica World), secrets (Retro Mail's
  Google/Microsoft ids: from the environment at build time), signing keys
  and update keys (`*.secret`; the tests make their own in a temporary
  folder), build outputs, or real
  personal data in examples and tests (sample data is made up: names, and
  numbers like +968 0000 0123).
- **Third parties:** a part of someone else's (a font, data, code) goes
  into `THIRD-PARTY-NOTICES.md` with its license text beside it; nothing
  GPL is linked into apps (FreeFont's font exception covers the fonts).
  A package's dex with a library in it (Media3, Guava) keeps the library's
  notice beside the dex (`NOTICE.txt`); a library whose license does not
  let it be passed on does not go in a dex kept here.
- **Commits and pushes:** only the developer pushes.
