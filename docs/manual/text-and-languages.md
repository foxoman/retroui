# Text, icons and languages

Fonts, icons, an app in Arabic and other languages, screen readers and input methods.

[The manual](README.md) · before: [Looks, colors and the window's frame](looks.md) · next: [Jobs, undo, pages and words](jobs-undo-pages.md)

On this page: [Text and icons](#text-and-icons) · [A font of the app's own, for a part of its text](#a-font-of-the-apps-own-for-a-part-of-its-text) · [Spelling](#spelling) · [Translating an app](#translating-an-app) · [Screen readers and input methods](#screen-readers-and-input-methods)

## Text and icons

```nim
text(x, y, "Plain", c)
text(x, y, "Big bold", c, style(bold = true, size = 2.0))
text(x, y, "مرحبا بالعالم", c)                  # joined, right to left
label nfFolderOpen & " Documents"              # an icon inside text
toolButton(nfCopy, "Copy", size = 1.3)
image(x, y, glyphIcon(nfFolder, color(222, 170, 40), 24))   # as an Icon
```

`TextStyle` has `bold`, `italic` (the font's own italic, not a slanted
copy), `mono` (FreeMono), `serif` (FreeSerif), `read` (a paragraph's text;
the UI's font), `underline`, `strike`, `size` (times the UI's text size)
and `rtl`. `textWidth`, `lineHeight` and
`FontH` measure. The icon constants (`nfFolder`, `nfCog`, `nfGithub`...,
`nerdIconNames` lists them all) come from Font Awesome, Material Design,
Seti and Devicons via Nerd Fonts. Characters in no built-in font (CJK)
come from the system's fonts, and emoji are the system's own pictures. A color
that shows a part of itself (`withAlpha`) does so in text as in a shape.

**Drawing.** Apps draw into one software framebuffer cut in tiles: only
the tiles whose commands changed are drawn (on all cores) and sent, and a
picture changed in part (`changed(bitmap, rect)`) only there; nothing at
all when nothing changed. The framebuffer is the window's own memory where
the system lends it -- shared with the X server (MIT-SHM) on X11, a DIB
section on Windows -- so a frame is never copied on its way to the screen
(`RETRO_SURFACE=0` copies it, as before 0.26). Where the platform has OpenGL ES 2 / OpenGL 2.1
(EGL on X11, Wayland, the screen driver and Android, WGL on Windows, OpenGL
on macOS, OpenGL ES on iOS, SDL's on SDL, WebGL 2 in a browser with a real
GPU -- loaded at run time, nothing to link; 0.99.3 for macOS, iOS,
Wayland, the screen and SDL) the frames are drawn by the GPU instead: the same commands as
rectangles from textures the CPU makes once (text, icons, shapes),
pictures as textures sent only where they changed. A start-up self-test,
a fall back to the CPU and a guard against a crash at start keep a bad
driver from hurting; `setGpuMode(gmAuto/gmGpu/gmCpu)` or "Drawing" in
`appearanceSettings` chooses. The text is drawn at the screen's own
resolution on every screen; on HD and 4K screens pixel icons are scaled
with Scale2x and Scale3x, and small marks are drawn at the screen's
resolution (`setHdText(false)`: the pixels of 1998, magnified). There is a true-black OLED theme; in it (and in Dark) the pixel icons are
drawn as their line twins -- Nerd Fonts symbols in the text's color, crisp
at any size (`setIconStyle`).

**Big images.** The photo engine (`retroui/photo`) shows a change being made
with the mouse -- a layer moved, transformed, adjusted -- before it is done
(`LivePart`): the view's pixels are composited straight from the layers at
the view's size, and the full-size pixels change once, when it is put down
(`touchWhole` hands the old ones to the undo step without a copy). On a
70-megapixel photo, dragging a layer costs about 8 ms a frame and Free
Transform 25 ms.

**The fonts.** Every app's text is in **the system's font** unless
it chooses otherwise -- Segoe UI on Windows, San Francisco on macOS, the
desktop's own on Linux (KDE's, GNOME's or MATE's setting, else fontconfig's
sans-serif), Android's (Roboto, or its maker's), San Francisco on iOS where
its files can be read -- with its bold and italic, and **FreeSans** for the
letters it lacks (Arabic, most often) and on the web or wherever no font of
the system's can be read (`ufSystem`, `systemFontRead()`, `systemFontName()`;
`setUiFont(ufSans)` before `app` for FreeSans always; `RETRO_FONT=sans`
to try; tests and the guide's pictures build with `-d:retroNoSystemFont`).
FreeSans's Arabic is **RetroSans**'s, my own, drawn to FreeSans's weight,
heights and baseline -- Latin and Arabic of one size and weight in a mixed
line -- in its regular, bold, oblique and bold oblique (the Arabic has an
italic too), merged into the kit's FreeSans by `tools/genfreefont.py
--arabic` with FreeSans's Latin, Greek, Cyrillic and Hebrew as they were.
Its Arabic is shaped by its own OpenType tables: the joining forms from
GSUB, the vowels and marks where GPOS puts them. Paragraphs (`paragraph`,
Markdown's text, `style(read = true)`) and large numbers (`style(light =
true)`) are in the UI's font. A letter a face has not drawn (Thai, a symbol
in the bold) comes from GNU FreeFont in the same style, else its regular.
FreeSans carries FreeSerif's symbols -- check marks, crosses,
arrows, stars, boxes, 284 of them --: a ✓ in a label no longer unpacks and
reads FreeSerif the first time. A tab moves to the next stop, every
`TabStops` spaces (4), as in an editor.
Suhar App, the kit's font from 0.81 to 0.94, is gone, its names too (`ufSuhar` is `ufSans`, the `fSuhar` faces `fSans`...), and a look kept with it is FreeSans.

GNU FreeFont is built in, to be chosen in Appearance or by the app:
`setUiFont(ufSans)` gives **FreeSans** (in the manner of Helvetica and
Arial), `setUiFont(ufSerif)` **FreeSerif** (in the manner of Times),
`setUiFont(ufMono)` **FreeMono** (in the manner of Courier); monospaced
text (code blocks, editors, hex) is FreeMono whatever the UI's font, and
serif families in HTML, on the canvas and in documents are FreeSerif.
Italic and bold italic are the fonts' own italics, not slanted copies.
`setUiFontFile` takes a font of your own (its four styles in four files),
`setUiFontVariable` one variable font file for all of them (its weights,
its italic, its optical size following the text's size -- tested with a
font of weights and optical sizes, `SansVar-Test.ttf`: narrower letters at
64 pixels than at 12). Both take a file's bytes as a `string` or as
`fontFileBytes(path)`: the file mapped, not read, its bytes kept
once for the faces, the layout and the PDF writer.
A font with Arabic and GSUB's joining forms is shaped by its own tables,
with presentation forms or without them; its marks go where its GPOS puts
them, and where it has none the kit places them above or below their
letter by where most of the mark is (a damma's foot may cross the
baseline). Fully vowelled text -- a shadda and a vowel over a tall letter,
tanween under a deep one -- reaches past a font's line: a `label`, a
`paragraph`, `styledText` and a `heading` grow by what it reaches
(`inkReach`; a pixel past the line is left alone: of the interface's own
Arabic at 12 pixels a few lines grow, by two or three pixels -- a kasratan
under a letter, a vowel over a hamza), and `setTallLines(true)` makes every line, row and
field tall enough for it. A right-to-left paragraph in a left-to-right
interface sets its lines from the right (`lineStart`). `streamingText(t)`
is a paragraph that grows as it comes -- a model's answer, a log, a
transcript --: what came since the frames before fades in, piece by piece
. In the rich editor a
color or a link in the middle of a word keeps the font's kerning and forms
across its edges: the word is measured and drawn whole, cut to each piece.
**Arabic is everywhere:** FreeSans's own (RetroSans's) and FreeSerif's
in every style, joined, lam-alef as one letter, right to left among Latin
text, mirrored brackets; FreeMono draws its own in its regular and
FreeSans's in its other styles; a font of the user's or the system's
without Arabic gets FreeSans's in the same style. The same holds in text boxes,
the rich editor, `htmlView`, the canvas, PDF files and reports, and in
documents (`retroui/textengine`: FreeSans's and FreeSerif's OpenType
tables set the Arabic). Characters no
built-in font has (CJK) come from the system's fonts.

**Right to left** is the whole Unicode bidirectional algorithm (UAX #9):
numbers and brackets, the direction marks, and the explicit embeddings,
overrides and isolates (U+202A..202E, U+2066..2069) -- every case of
Unicode's conformance tests passes. The zero width non-joiner and joiner
steer the joining (Persian می‌خواهم) and never cut a word in two; text is
kept in its letters (joined shapes pasted in, or read from an old PDF,
come back as letters: `plainLetters`). In text boxes and the rich editor
the caret goes through a line as it reads -- Left goes on in an Arabic
line, a letter and its vowels are one step, Backspace takes a vowel off
and Delete a letter with its vowels -- and stands where the next letter
typed goes when Latin and Arabic meet; a selection of both is drawn where
its parts are. PDF files carry Arabic as it is written (`/ActualText`,
the letters themselves) and say their language (`lang`); an Arabic
sheet written to Excel opens right to left (`XlsxSheet.direction`). The
Arabic interface (`setUiLanguage("ar", @toolkitArabic)`, or
`setRightToLeft(true)` for the mirroring alone) mirrors the
frame, menus, lists, scroll bars and back and forward arrows -- a caption on
the right of its field, buttons in a row from the right --; `setRtlInterface`
changes only the direction mixed lines read in; text
boxes, documents and Markdown keep their own direction, and charts,
maps, the media controls (play, the time bar), check marks and pictures their sides
(`unmirrored(r): ...` for a sign of your own that a mirror would turn into another).
A text is never turned round, nor is a number of `drawTabular`. Words you draw a letter or a digit at a
time go across one by one, and read backwards: place them from the other end where `mirrorsNow()`.

In a control of your own there is nothing to turn by hand: the frame is mirrored whole, and the pointer with it. Three
things are left (0.99.60): the arrow keys, `wayKey()` in place of `ui.key` (KeyRight is the way on, whichever side
that is); an arrow drawn as a letter, `inWay(nfChevronRight)`; and what is read from its left in Arabic too -- a phone
number, code, a map --, drawn in `unmirrored(r): ...`.

The fonts are subsets of GNU FreeFont 0412 made by `tools/genfreefont.py`
from the fonts GNU publishes: Latin (with Latin-1, Extended-A and -B,
IPA, Vietnamese), Greek, Cyrillic, Hebrew, Arabic (FreeSans's RetroSans's,
FreeSerif, FreeMono),
Thai (FreeSerif: its vowels and tone marks stacked over and under their
letter by the kit, in labels and in documents alike), punctuation,
currency, arrows, mathematical operators, box drawing, geometric shapes
and the symbols the kit's own text uses -- the bold and italic styles the
letters, their symbols coming from the regular -- with their OpenType
kerning, marks, ligatures and Arabic forms, without the TrueType hinting.
FreeFont's twelve files take 1.37 MB in every app, FreeSans's Arabic 0.49 MB
of it -- 0.43 MB less than with Suhar App (packed with LZMA by `tools/packlzma.py`, unpacked when a face is first
used; the faces every program unpacks as it starts, the UI's text, its bold
and the icons, with zlib, five times as fast to unpack).
An app that wants more for its documents' type carries Dastkhat
(`retroui/dastkhat`, 160 KB packed): Arabic, Persian and Latin in one
variable font, nine weights from Thin to Black, each a style of its family
-- Retro Atelier's new text is in it; and three Arabic families for books
and text (`retroui/arabicfonts`, 640 KB packed): Scheherazade New and
Lateef (SIL's naskh faces, for Arabic, Persian, Urdu, Pashto, Sindhi) and
Markazi Text, Regular and Bold each.

**Crisp at every scale.** Glyphs are drawn by the kit's own TrueType
engine (`retroui/ttf`; .otf and .ttc fonts' PostScript outlines, as most Chinese, Japanese and
Korean ones have -- CFF, and CFF2 at its default instance -- read from the file a letter at a time: `retroui/cff`),
at the screen's own resolution, on the CPU and the
same masks on the GPU: the coverage of each pixel computed exactly, in
gray, the baseline, x-height, cap height and ascender set on whole pixels
at small sizes (below 26 pixels to the em), the strokes as the font draws
them (FreeSans' stems, a little over a pixel at 12, keep their weight),
letters placed at quarter pixels without drift; FreeMono's thin strokes
(half a pixel at 12) are darkened to a whole pixel there; small text is
drawn with a light gamma (1.2). Lines take the font's own line gap.

**What a phone's keyboard still holds.** The word being typed stands underlined at the caret and goes into the box's text at a
space or Enter: `ui.composing` meanwhile. The kit's boxes draw it; `withWord(query)` is the text with it, for a search as one types, and
`keyboardForget()` lets go of it when your code sets the text.

**Emoji** in the UI's text -- a label, a button, a text box, a terminal -- are
the system's, in their own colours, one picture each laid in the line as a
letter is: a face with its tone of skin, a family joined, a flag. Android, iOS,
macOS and a browser paint them; on Linux and Windows the kit reads the
system's font of them (Noto Color Emoji, Segoe UI Emoji), or one your app
brings (`useEmojiFont`). The older signs, a star or a heart, are letters where a
font has them, unless U+FE0F follows. `setColorEmoji(false)` draws them all in the text's ink.
A set of the app's own is `setEmojiPainter(painter)`: a proc that gives the picture of one, asked once for each and each
size; where it gives none, the system's is drawn (`systemEmoji` is that one, for anywhere else).

**Colour fonts.** In documents (`retroui/textengine`: the
canvas, PDF, SVG), a colour font's glyphs are drawn in its colours: layers
of colour (COLR and CPAL, any of its palettes) and pictures (sbix, as
Apple's emoji are; CBDT, as Noto Color Emoji is), turned and scaled with
their text. A character no font of the text's has comes from an emoji
font in the font folders. In a PDF the pictures go in as pictures and the
other letters stay text.

**Every font Windows has.** Besides TrueType and OpenType (.ttf, .otf,
.ttc, .otc), the kit reads the older kinds and web fonts, each made a
TrueType font as it is read (`retroui/fontconv`): the bitmap fonts of
Windows (.fon, .fnt -- MS Sans Serif, Courier, Fixedsys, System,
Terminal: each size a face of its own, "Regular 13px", each pixel a
square, so they draw sharp at their size), PostScript Type 1 fonts (.pfb,
.pfa: Adobe Type Manager's), WOFF web fonts. A symbol font (Wingdings,
Symbol) is typed as Windows types it -- "a" gives its first picture --,
the Arabic fonts of Windows 3.1 and 95 (Traditional Arabic, Simplified
Arabic of then: no Unicode map) are read through their old encoding
(HarfBuzz's private-use map; the ones encoded as Windows-1256 shaped
with HarfBuzz's own lookups for them), and
an Arabic font without shaping tables is joined and its marks placed as
HarfBuzz does it. Arabic is shaped glyph for glyph as HarfBuzz 15 shapes
it (13 Arabic fonts checked, every glyph, advance and offset), and the
bidirectional algorithm passes every line of Unicode's own conformance
tests -- all of it the kit's own Nim, no HarfBuzz or FriBidi linked.
Hebrew and Thai are shaped as HarfBuzz's own shapers
shape them (Hebrew's points in their order and, in a font that does not
place them, its presentation forms; Thai and Lao's SARA AM taken apart). When two files have one family and style -- the old
Traditional Arabic and today's -- the one with a Unicode map is drawn. A
font folder lists the files it could not read and why
(`unreadFontFiles`: a WOFF2 web font is not read yet).

**Sharp text** (`setSubpixelText(true)`, or "Text edges: Sharp" in
`appearanceSettings`; `RETRO_TEXT=sharp`) draws the letters in the
screen's red, green and blue strips, three times as fine across, as
Windows' ClearType does, the stems then fitted to the pixels: off by
default on every platform, used on screens of one device pixel per pixel
(it follows Windows' strip order, RGB or BGR).

`loadUiFontFile(path)` gives a font of the user's (a .ttf, or the first
face of a .ttc; its bold, italic and bold italic beside it when they are,
"X-Bold.ttf", "X-Italic.ttf"...); an app built with
`-d:retroAppFont=path/X-Regular.ttf` carries its own and starts with it
(`useAppFont`). Choose before `app` for one app's default, or at any
time; `uiFont()` tells which is on; `appearanceSettings` puts the choice
in an app's Settings -- the system's ("System (its name)"),
FreeSans, FreeSerif, FreeMono, a font the system has (`installedFonts()`) or
a font file -- and `storeAppearance` / `restoreAppearance` keep it (a choice stored
before FreeFont, or a font kept when it was the default, is the default now;
Suhar App chosen is FreeSans; a font file stays one). `builtinUiFonts` lists
the built-in fonts for a menu of an app's own, `uiFontKey` / `uiFontOfKey`
name them in its settings ("system", "sans", "serif", "mono"; the words
of before -- "suhar", "w98", "kawkab"... -- still read). The fonts' names of before
are gone: for `ufSuhar`, `ufW98`, `ufRetro`, `ufSmooth`, `ufOpenSans` write
`ufSans`, for `ufKawkab`, `ufFixedsys` `ufMono`, for the faces `fSuhar`... `fSans`...

**Licences.** GNU FreeFont is under the GNU GPL v3 or later with the
font exception ("if you create a document which uses this font, and embed
this font or unaltered portions of this font into the document, this font
does not by itself cause the resulting document to be covered by the GNU
GPL"), `src/retroui/fonts/LICENSE-FreeFont.txt`; the subsets keep that
text, and the files GNU publishes (and their FontForge sources) are where
the licence says. The rest of the kit is MIT; the icon font is the Nerd
Fonts symbols (MIT and SIL OFL, `src/retroui/fonts/LICENSE-NerdFonts.txt`).
An app that hands out its binaries hands out the fonts in it: keep the
licence text with it (the About box's credit is `RetroFontCredit`).

**Pixel icons** (`retroui/pixelicons`) are used the same way, as text:

```nim
toolButton(pxCopy, "Copy", size = 1.3)          # a 3.1-style tool bar icon
iconLabel(pxFolder, "Documents")
image(x, y, glyphIcon(pxComputer, black, 32))   # the 32x32 art at 32
label retroOr(pxSave, nfSave) & " Save"         # pixel icon, or the Nerd one
```

There are 328 (`pixelIconNames` lists them): folders and places, drives,
file kinds, the tool bar's actions, the message box signs, the
hourglass, charts, maps, mail, calendar, clock, media keys, an image
editor's tools and panels, a drawing program's (every tool its own),
and more. Each has 16x16 and 32x32 art and is drawn at a whole number
of screen pixels per art pixel; disabled ones look embossed. Set
`retroIcons = false` to have `retroOr` (and the toolkit's own parts) use
the Nerd icons. The art is original, drawn in the manner of 3.1, made by
`tools/genicons.py` (and each icon's line twin, for the dark schemes, chosen
in `tools/genlineicons.py`).

**India's scripts, Khmer, Burmese.** Hindi, Marathi, Nepali, Bengali, Assamese,
Punjabi, Gujarati, Odia, Tamil, Telugu, Kannada, Malayalam, Khmer and Burmese are put
together as their readers write them (conjuncts, signs before and round a letter), the
very glyphs HarfBuzz picks, and the caret steps over a syllable whole. The letters come from
your font or the system's: the kit carries none of these.

**Sinhala, Tibetan, Javanese and their like.** Sinhala, Tibetan and Dzongkha, Javanese, Balinese,
Sundanese, Buginese, Batak, Cham, Tai Tham, Tai Viet, Kayah Li, Rejang, Lepcha, Limbu, Saurashtra,
Syloti Nagri, Meetei Mayek, Chakma and Tagalog's old letters are put together the same way, with
the same check against HarfBuzz. Not yet: Mongolian, and the scripts of the past.

## A font of the app's own, for a part of its text

```nim
let heading = appFont("heading", readFile("Nice-Regular.ttf"), readFile("Nice-Bold.ttf"))
styledText("Menu of the day", style(font = heading, size = 2, bold = true))
editArea(note, h = dp(240), style = style(font = heading, size = 1.2))
```

(0.99.62) Eight at a time, each by its name: `style(font = n)` in any text, text box or
`withTextStyle`; bold and italic are made from the plain one when they are not given. The rest of the
interface keeps its font. Asked for again by its name (`appFont("heading")`) it is found with no file
read; 0 says it has made room for another, or was never given. `dropAppFont` lets it go.

A text area's letters for a page or a tool that marks them: `editLetterAt(s, x, y)` the letter under a
point, `editLetterPlace(s, at)` where one is, `editSelection(id)` what is chosen, `selectInEdit(id, a, b)`
chooses.

## Spelling

```nim
import retroui, retroui/spell
edit(title, spell = true)                 # a red line under a misspelled word ...
editArea(note, spell = true, lines = 6)   # ... a right click: corrections, Ignore, Add to Dictionary
setSpellBoxes()                           # or every box of several lines
```

The checker is the system's: Windows', macOS's and iOS's, the Android keyboard's, Hunspell or
Enchant on Linux. Where there is none -- a web page, Linux without them, a tiny program -- the
kit reads Hunspell's dictionaries itself (`retroui/spelldict`): `retrokit spell en ar` puts
them in `dict/` beside your app, each with its own license (most are GPL, LGPL or MPL: read
it before you ship one), `retrokit web` packs that folder, `-d:retroSpell=dict/en_US,dict/ar`
builds them into the program, `spellFolder("...")` names another folder. Each word is
checked in the language of its script, so Arabic and English mix in one box.

## Translating an app

Every text the kit shows -- a label, a button, a menu, a tab, a title, a
tooltip, a status line passed through `tr` -- is looked up in the tables
the app gives `setUiLanguage`; a text with no translation stays as it is.
Arabic, Persian, Hebrew and Urdu lay the window out right to left.

```nim
import retroui, retroui/lang_ar                  # the toolkit's own words in Arabic

const myArabic = [
  ("&File", "ملف"),                              # ("File": the & of a mnemonic is left out of the key)
  ("Save changes?", "حفظ التغييرات؟"),
  ("Could not open ", "تعذّر فتح "),              # (a part glued to a value keeps its spaces)
]
setUiLanguage("ar", @toolkitArabic, @myArabic)  # "" or "en": English again
```

- **The keys** are the code's texts exactly as written, the `&` of a
  mnemonic taken out ("&File" is "File", "Black && &White" is "Black &
  White"); "...", ":" and capitals stay. Shortcuts are not part of a key.
- **A text with a number**: `trn(n, "{n} file", "{n} files")`, its
  forms in each language's order (Arabic's six: zero, one, two, few,
  many, other -- `pluralForm`).
- **A text glued from fixed parts and values** (`status = "Could not
  open " & name`, `$n & " pages left"`, `"Page " & $i & " of " & $n`):
  its fixed parts are keys of their own, with their spaces as the code
  glues them ("Could not open ", " pages left", " of "); `tr` -- and so
  every control -- translates them when the text starts or ends with one,
  and keeps the values as they are.
- **For a translator without Nim**: `retrokit strings app.nim --lang:ar`
  writes every text the app shows into `app-ar.txt`, a line each,
  `English = translation` (empty: not done yet). Run it again after
  changing the app: what is translated stays, new texts are added. The app
  reads it with `setUiLanguage("ar", @toolkitArabic, loadUiStrings(getAppDir() / "app-ar.txt"))`.
- **Finding what is not translated**: `RETRO_LANG=pseudo ./app` shows
  every text that goes through the tables stretched and between brackets
  (`[Šåvé ··]`): what is still plain English on screen is not looked up
  -- a text drawn without `tr` -- and what is stretched has no entry yet.
- **The toolkit's own words** (OK, Cancel, the file dialogs, the color
  picker, the about box...) are in `src/retroui/lang_ar.nim`
  (`toolkitArabic`); for another language, give a table of them too.
- **Retro Atelier's** Arabic is `examples/photo/lang_ar.nim` (the words
  of its menus, panels, dialogs and tool hints); Preferences > Interface >
  Language switches it at once. To add a language, copy that file to
  `lang_xx.nim`, translate its right-hand sides, and add it beside
  Arabic in `applyLanguage` (`examples/photo/prefs.nim`).

## Screen readers and input methods

Every control tells screen readers what it is, its name, its value and
its state as it is drawn: Orca on Linux and BSD (AT-SPI, over D-Bus,
which the kit speaks itself), NVDA, JAWS and Narrator on Windows (UI
Automation), VoiceOver on macOS and iOS, TalkBack on Android. A label
names the control after it, so a form needs nothing more:

```nim
row([70, -1]):
  label "&Name:"        # read as the text box's name
  edit name
if button("&Save"): save()
```

The screen reader moves the focus, presses buttons and menu items, checks
boxes, picks list and grid items, tree nodes and calendar days, puts text
in a box and moves sliders and spin boxes: each comes into the next frame
as the click or the typing would. The grid is read as a table (its
headers, the rows in view, their cells), the tree with each item's depth
and whether it is open, a chart by its title, kind and series and the
point the keys are on. The tree is made only while a screen reader
listens; `RETRO_ACCESS=1` makes it without one, to try it.

What an app draws itself is not read until it says what it is:

```nim
let r = canvas(dp(300), dp(200))
drawSales(r)
accessNode(arImage, "Sales by month", id = 0, r = r)   # a picture, read by its name
accessName("Delete")                                   # an icon-only button's name
if toolButton(nfTrash): deleteIt()
```

`accessBegin` / `accessEnd` group nodes (a list of your own, its items
`accessNode(arListItem, ...)` with `accessItem`), `accessRange` gives a
value a range, `accessible()` says whether a screen reader listens. A
custom control takes a screen reader's press through `interact`, as a
click. An open drop-down's items are read and pressed; a control the
screen reader asks to see is scrolled to in every view that scrolls
(`wantSeen()` for a view of your own).

**An app that is a keyboard** (Android, 0.99.58) is read too: TalkBack says the key under the finger and types the one
it is lifted from. Its buttons need nothing; a key drawn by hand needs `accessNode(arButton, "a", id = id, r = r)`
([system](../system.md#an-app-that-is-a-keyboard)).

**The keyboard alone.** Tab stops at every control, in the order they
are drawn (`tabStops()`; a range slider's two ends are two stops), and
Shift+Tab goes back; `tabIndex 1`, `tabIndex 2`... before controls put
them first, in that order, as HTML's tabindex does (Retro Designer writes
them when its Tab order's numbers are dragged). A run of tool buttons --
a tool bar's, a palette's tools -- is one stop, as in Windows: the arrows
go along it, Home and End to its ends, Space or Enter presses the one
lit; a window starts at its first box or list, not at its tool bar.

F6 and Shift+F6 go from one part of the window to the next: its tool
bars, the panes of a split, the docked panels, the MDI windows and
palettes, the menu bar (its first menu opened) -- each part's control
that had the focus last; `area "key": ...` makes a part of your own
layout one. In an app whose keys are its canvas's when nothing is focused
(`autoFocus = false`), the canvas is one of them. An app that gives Tab a
meaning of its own -- an
image editor hides its panels with it -- does so only when
`not focusInControls()`, and sets `autoFocus = false` when its keys
belong to its canvas until a control is clicked (Retro Atelier and Retro
Board do both). `tests/drive/run.sh` walks every page of the kit's apps
with Tab alone: each control reached, each one named, no letter
underlined twice where one Alt reaches both. In a menu, a letter two
items share lights the next of them (Enter then chooses it), as Windows'
menus do; a submenu opens by its letter.

**Input methods.** What the system's input method is composing (pinyin,
kana, hangul, a phone keyboard's word) is drawn underlined in the text, which
goes on round it, and typed when it is settled -- by the keyboard, or by a press
anywhere, so a Send button has the last word too: XIM on X11, IMM on Windows,
marked text on macOS, GTK 4's preedit, the kit's own input connection on
Android, UITextInput on iOS, SDL 2's and SDL 3's text editing (their
candidates under the caret). For a text box of your own `ui.composing` holds it
and `drawComposed` draws it. Android's keyboards see the text round the caret, so they put
a capital at a sentence's start and correct a word you tap; `textKeyboard(kbText,
caps = kcWords)` before a name's box asks for one at each word, `kbCode` for
letters as they are typed (`noteTextAround` for a box of your own). On a phone a box that takes the focus while the on-screen
keyboard comes up is scrolled above it, and the keyboard goes when the
focus leaves the box (`keyboardWanted()`).

**Scaling.** The window takes the scale of the screen it is on -- on X11
the monitor's DPI (RandR), on Windows and macOS the system's -- and again
when it moves to another monitor; at 125 %, 150 % or 175 % controls and
text are the size asked for, and lines stay on whole pixels.
