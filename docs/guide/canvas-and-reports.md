# Canvas and reports

[The guide](../controls.md) · Before: [HTML, Markdown and rich text](html-markdown-and-rich-text.md) · Next: [Sound and video](sound-and-video.md)

## canvas: your own drawing

Room for your own drawing: draw into the rectangle it returns with `fill`, `box`, `line`, `text`, `image`, `drawBitmap`, and the smooth `disc`, `ring`, `roundRect`, `polygon`, `thickLine`, `pieSlice`.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![canvas: your own drawing, normal](../controls/canvas-normal.png) | ![canvas: your own drawing, touch screen](../controls/canvas-touch-screen.png) | ![canvas: your own drawing, dark scheme](../controls/canvas-dark-scheme.png) |

```nim
let r = canvas(280, 110)
fill(r, color(255, 255, 240))
box(r, ui.theme.frame)
roundRect(rect(r.x + 12, r.y + 12, 100, 40), 8, color(0, 0, 128))
text(r.x + 26, r.y + 24, "Drawn", color(255, 255, 255), true)
disc(float(r.x + 180), float(r.y + 55), 30, color(200, 0, 0))
line(r.x + 12, r.y + 90, r.x + 268, r.y + 70, color(0, 128, 0))
```

**API**

```nim
proc canvas*(w, h: int): Rect
```

Room for your own drawing: draw into the returned rectangle with
`fill`, `box`, `hline`, `vline`, `text` and `image`. `w` and `h` are
pixels as they are (0 or less for `w`: all the width there is): give
`dp(74)` for a size that follows the UI's scale, as a row's widths do
by themselves.

```nim
proc fill*(r: Rect; c: Color)
```

A solid rectangle (see-through when the color's alpha is not 0 or
255: a selection's highlight over a picture).

```nim
proc fill*(x, y, w, h: int; c: Color) {.inline.}
```

A solid rectangle at `x`, `y`, `w` x `h`.

```nim
proc box*(r: Rect; c: Color; t = 1)
```

A rectangle outline `t` pixels thick, inside `r`.

```nim
proc line*(x1, y1, x2, y2: int; c: Color)
```

A one-pixel line in any direction.

```nim
proc disc*(cx, cy, r: float; c: Color)
```

A filled circle centered at `cx`, `cy`.

```nim
proc roundRect*(r: Rect; radius: float; c: Color)
```

A filled rectangle with rounded corners.

```nim
proc roundRectShaded*(r: Rect; radius: float; top, bottom: Color)
```

A rectangle with rounded corners shaded from `top` at its top to `bottom` at its foot
(`top`'s alpha for both: see-through when it is not 255).

```nim
proc roundFrame*(r: Rect; radius, width: float; c: Color)
```

The outline of a rectangle with rounded corners, `width` thick, inside `r` (a hairline:
1) -- what is in it left as it is.

```nim
proc textCells*(x, y: int; s: string; c: Color; st: TextStyle; cellW: int)
```

Plain ASCII `s` in style `st` (monospaced: `mono`), each letter in a cell of its own
`cellW` wide from `x` -- where `text` would put each one alone: a terminal's row, a grid of
letters. One command for all of them, not one a letter. Not plain ASCII: drawn by `text`.

```nim
proc drawBitmap*(r: Rect; b: Bitmap)
```

Draw `b` stretched into `r`; the pixels are sampled at the screen's
full resolution, so a photo stays sharp at any zoom.

```nim
proc readScreenPixel*(x, y: int)
```

An eyedropper's color from anywhere in the window: asks for the pixel the
screen shows at `x`, `y` (logical pixels, as on the screen -- not
mirrored in an Arabic interface); it is read as the next frame is drawn,
by the GPU or the CPU, and `screenPixelRead` gives it (0xFFRRGGBB) once
`done`.

```nim
proc screenPixelRead*(): tuple[done: bool; color: uint32]
```

The pixel `readScreenPixel` asked for (0xFFRRGGBB), once a frame was shown.

## canvas2d (the HTML5 Canvas 2D API)

The whole HTML5 Canvas 2D API in Nim: paths, curves, gradients, patterns, shadows, text, pictures, transforms and compositing, as on the web. `newCanvas2D` draws off screen (`toBitmap`, `savePng`).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![canvas2d (the HTML5 Canvas 2D API), normal](../controls/canvas2d-normal.png) | ![canvas2d (the HTML5 Canvas 2D API), touch screen](../controls/canvas2d-touch-screen.png) | ![canvas2d (the HTML5 Canvas 2D API), dark scheme](../controls/canvas2d-dark-scheme.png) |

```nim
canvas2d(ctx, 360, 210):
  let sky = ctx.createLinearGradient(0, 0, 0, 210)
  sky.addColorStop(0, "#000080")
  sky.addColorStop(1, "#1084d0")
  ctx.fillStyle = sky
  ctx.fillRect(0, 0, 360, 210)
  ctx.fillStyle = "#2e7d32"
  ctx.beginPath()
  ctx.moveTo(0, 210)
  ctx.bezierCurveTo(110, 100, 220, 220, 360, 130)
  ctx.lineTo(360, 210)
  ctx.closePath()
  ctx.fill()
  ctx.shadowColor = "rgba(0, 0, 0, 0.5)"
  ctx.shadowBlur = 8
  ctx.shadowOffsetX = 4
  ctx.shadowOffsetY = 4
  ctx.fillStyle = "gold"
  ctx.beginPath()
  ctx.arc(270, 60, 34, 0, 2 * PI)
  ctx.fill()
  ctx.shadowColor = "transparent"
  ctx.font = "bold 20px sans-serif"
  ctx.fillStyle = "white"
  ctx.fillText("Retro canvas", 16, 34)
```

**API**

```nim
template canvas2d*(ctx: untyped; w, h: int; body: untyped)
```

A canvas `w` x `h` (logical pixels; `w` <= 0: the room's width) in the
layout, its context named `ctx` in `body`:

```nim
canvas2d(ctx, 300, 200):
  ctx.fillStyle = "navy"
  ctx.fillRect(10, 10, 100, 50)
  if ctx.input.clicked: echo "clicked at ", ctx.input.x, ", ", ctx.input.y
```

```nim
template canvas2dWith*(ctx: untyped; w, h: int; options: CanvasOptions; body: untyped)
```

`canvas2d` with options: `canvas2dWith(ctx, 400, 300,
CanvasOptions(retained: true, key: "pad")): ...`.

```nim
proc beginCanvas2D*(w, h: int; key = ""; retained = false; focusable = false;
                    captureDrag = true; captureWheel = false): Canvas2D
```

A canvas `w` x `h` logical pixels in the layout (`w` <= 0: as wide as
the room); draw on what it returns, then call `endCanvas2D` (the
`canvas2d` template does both). Each frame starts with a fresh state;
the pixels are made again only when the drawing changed. `retained`:
the picture stays from frame to frame and only what you draw is added
(`reset` clears it). `focusable`: it takes the keyboard (Tab, a click)
and reports keys in `input`. `captureDrag`: a finger dragging on it
draws (reported in `input`) instead of scrolling the page.
`captureWheel`: the wheel over it is the canvas's, not the page's.

```nim
proc newCanvas2D*(w, h: int; pixelRatio = 1.0): Canvas2D
```

A canvas of `w` x `h` (logical pixels) without a window: draw on it,
then take `toBitmap`, `getImageData` or `savePng`. `pixelRatio`:
backing pixels per logical pixel (2 for a sharper picture). Sizes are
capped at 8192 pixels a side.

## reportView (an HTML template: PDF, printing)

Reports, invoices and lists laid out on pages, from an HTML template and data or from Nim code; shown on a gray desk with page buttons and zoom, saved as PDF or PNG, or printed.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![reportView (an HTML template: PDF, printing), normal](../controls/reportview-normal.png) | ![reportView (an HTML template: PDF, printing), touch screen](../controls/reportview-touch-screen.png) | ![reportView (an HTML template: PDF, printing), dark scheme](../controls/reportview-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![reportView (an HTML template: PDF, printing), keyboard focus](../controls/reportview-keyboard-focus.png) |

```nim
let shotReport = reportFromHtml(renderTemplate(shotTemplate, %*{
    "number": "Q-118", "customer": "Al Noor Trading", "total": 268.5, "lines": [
    {"name": "Business cards", "qty": 2, "amount": 25.0},
    {"name": "Letterheads", "qty": 3, "amount": 76.5},
    {"name": "Roll-up banner", "qty": 1, "amount": 167.0}]}))

reportView(shotReport, height = 360)
```

**API**

```nim
proc reportView*(r: Report; height = -1; key = ""): ReportViewEvent {.discardable.}
```

The pages of `r` on a gray desk, one under the other, with page
buttons and a zoom list above them (fit the width, the whole page, 50%
to 200%; 100% is the paper's real size on a 96 dpi screen). The wheel
and the standard scroll bars move through the pages (Shift + the wheel
sideways, Ctrl + the wheel zooms); a finger or a mouse drag moves them;
with the keyboard focus: arrows, Page Up / Page Down, Home / End, + and
-. A click on a link reports it in `link`. `height` -1 takes the room
left; `key` tells two views apart. Pages are drawn once per zoom and
kept (the last 6), so scrolling is quick.

```nim
proc reportViewPage*(key = ""): int
```

The page the `reportView` with `key` shows (from 0).

```nim
proc reportFromHtml*(html: string; baseDir = ""; title = ""): Report
```

A document from HTML -- typically a filled-in template
(`reportFromHtml(renderTemplate(tpl, data))`). It reads:

- `h1`-`h4` (titles), `p`, `div`, `br`, `hr`, `pre`, `blockquote`,
  `ul` / `ol` / `li`
- `b` / `strong`, `i` / `em`, `u`, `code` / `tt` / `kbd`, `small`,
  `a href` (links), `span` and `font` with `style="color: #c00;
  font-weight: bold; font-style: italic; font-size: 14px"`
- `table` (`border="1"`: lines around every cell), `thead` / `tbody` / `tfoot`
  (totals), `tr`, `th`, `td`
  with `colspan`, `align`, `width` (px, pt or %) and a background
  (`bgcolor`, `style="background: ..."`); a header cell's `align` is
  its column's; `class="plain"`: no lines or shading (for layout)
- `img src width height` (PNG, JPEG, BMP files, relative to
  `baseDir`; in a table cell, above the cell's text)
- `style="text-align: center | right"` and `dir="rtl"` on blocks,
  `style="page-break-before: always"` (or `class="page-break"`) for a
  new page
- `<header>` and `<footer>`: the text of every page's top and bottom;
  with spans in them, the first goes left, the last right
  (`{page}` and `{pages}` are filled in); `<title>`: the title

Scripts, styles and forms are left out. Anything else shows its text.

```nim
proc renderTemplate*(tpl: string; data: JsonNode): string
```

The template `tpl` filled in from `data` (see the module's notes for
what a template holds). Parsed templates are kept, so rendering the
same one again is quick.

```nim
proc renderTemplate*[T: not JsonNode](tpl: string; data: T): string
```

The template filled in from any Nim value that `%` (std/json) turns
into JSON: objects, tables, sequences, tuples.

```nim
proc newReport*(title = ""; author = ""; page = A4): Report
```

An empty document with 2 cm margins and 10 pt text.

```nim
proc header*(r: Report; left = ""; center = ""; right = "")
```

The text at the top of every page, at the left, middle and right.
`{page}`, `{pages}`, `{title}` and `{date}` are filled in.

```nim
proc footer*(r: Report; left = ""; center = ""; right = "")
```

The text at the bottom of every page (see `header`):
`doc.footer("", "Page {page} of {pages}", "")`.

```nim
proc newTable*(headers: openArray[string] = []; widths: openArray[float] = [];
               aligns: openArray[Align] = []; grid = false; zebra = true): ReportTable
```

A table with a header row of `headers` (repeated on every page; none
when empty). `widths`: > 0 points, < 0 shares (`[-3.0, -1, -1]`: the
first column three times as wide), `aligns` per column.

```nim
proc addRow*(t: var ReportTable; cells: openArray[string])
```

A row of plain cells.

```nim
proc addRow*(t: var ReportTable; cells: openArray[Cell])
```

A row of cells made with `cell`.

```nim
proc addTotals*(t: var ReportTable; cells: openArray[string])
```

A totals row: bold, with a line above it.

```nim
proc savePdf*(r: Report; path: string)
```

Writes the document as a PDF file -- first to a temporary file next to
it, then moved into place, so a reader never sees half a file. Raises
`IOError` (or `OSError`) when it cannot.

```nim
proc savePng*(r: Report; index: int; path: string; dpi = 150.0): bool {.discardable.}
```

Writes page `index` (from 0) as a PNG picture at `dpi`.

```nim
proc printReport*(r: Report; jobName = ""; printer = ""): tuple[ok: bool; message: string]
```

Prints the document (see `printPdf` for each system): it is written as
a PDF file in a temporary folder first.

```nim
proc printPdf*(path: string; jobName = ""; printer = ""; pages = 0): tuple[ok: bool; message: string]
```

Sends the PDF file `path` to a printer, and says what happened (or why
it could not) in `message`:

- Linux, the BSDs, macOS: through CUPS (`lp`) to `printer`, or the
  default one; it fails cleanly when no printer is set up.
- Windows: to the app that prints PDF files (the "print" verb), so a
  PDF reader must be installed (Acrobat Reader, SumatraPDF, Foxit...).
- Android: the system's print dialog (its printers, Save as PDF);
  `pages` (if known) shows there.
- iOS: not available yet.
- A web page: the browser's print dialog, with the PDF in it (its
  printers, Save as PDF).

## pdfView

A PDF file's pages one under another, each drawn at the size it is shown; the wheel, the scroll bars and a finger move along, Ctrl and the wheel zoom. Call `addPdfPreviews()` once at the start: it teaches the toolkit to draw PDF pages (and the file controls to show them). `pdfPreview` gives a file's first page as a picture. From `retroui/pdfview`.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![pdfView, normal](../controls/pdfview-normal.png) | ![pdfView, touch screen](../controls/pdfview-touch-screen.png) | ![pdfView, dark scheme](../controls/pdfview-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![pdfView, keyboard focus](../controls/pdfview-keyboard-focus.png) |

```nim
addPdfPreviews()
var quotePdf = openPdfView(getHomeDir() / "Documents" / "Quote Q-118.pdf")

pdfView(quotePdf, height = 300)
```

**API**

```nim
proc pdfView*(v: PdfView; height = -1; w = 0): PdfViewEvent {.discardable.}
```

The pages of `v` one under another on a gray ground, each drawn at the
size it is shown (while it is being drawn, the one drawn before, or a
blank page). The wheel and the scroll bars (a finger) move along;
Ctrl + the wheel zooms; a double click (a double tap) goes between as
wide as the view and twice that. With the focus: Page Up / Down,
Space, Home, End, the arrows, + / - / 0 (as wide as the view).

```nim
proc openPdfView*(path: string): PdfView
```

Opens the PDF `path` to read (its pages are drawn when shown). Raises
`PdfError` when it is not one or is damaged past reading, `IOError`
when it cannot be read.

```nim
proc addPdfPreviews*()
```

Teaches the file widgets (lists, previews, Open dialogs) to show the
first pages of PDF and Illustrator files, and `pageAsync` to draw
their pages.

```nim
proc pdfPreview*(path: string; maxW = 512; maxH = 512): Bitmap
```

The first page of a PDF (or an .ai) drawn to fit `maxW` x `maxH`; nil
when it is not one.

## QR codes

`qrEncode` makes the QR code of a text, `qrBitmap` its picture, to draw with `drawBitmap` (or put in a report). From `retroui/qrcode`.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![QR codes, normal](../controls/qrcode-normal.png) | ![QR codes, touch screen](../controls/qrcode-touch-screen.png) | ![QR codes, dark scheme](../controls/qrcode-dark-scheme.png) |

```nim
let qr = qrBitmap(qrEncode("https://www.foxoman.net"), scale = 4)

drawBitmap(canvas(qr.w, qr.h), qr)
label "www.foxoman.net"
```

**API**

```nim
proc qrBitmap*(q: QrCode; scale = 4; border = 4; dark = color(0, 0, 0);
               light = color(255, 255, 255)): Bitmap
```

The code as a picture: `scale` pixels a module, `border` modules of
quiet zone (`light`) around it (4 is what the standard asks).

```nim
proc qrEncode*(text: string; ec = qrM; minVersion = 1; mask = -1): QrCode
```

The QR code of `text` (UTF-8): the smallest version from `minVersion`
that holds it at the error correction `ec`; the best mask, or `mask`
(0..7). Raises `ValueError` when it is too long for version 40 (2953
bytes at L, 2331 at M, 1663 at Q, 1273 at H; more digits).

---

[The guide](../controls.md) · Before: [HTML, Markdown and rich text](html-markdown-and-rich-text.md) · Next: [Sound and video](sound-and-video.md)
