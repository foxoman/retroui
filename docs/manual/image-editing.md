# Image editing

The engine of Retro Atelier: layers, selections, brushes, filters, type, PSD, PDF, books.

[The manual](README.md) · before: [Mail and chat](mail-and-chat.md) · next: [Web and HTML](web-and-html.md)

`retroui/photo` is an image editor's engine: documents of layers (opacity,
29 blend modes from Multiply to Luminosity, Preserve Transparency, the
Background, layer masks, adjustment layers), a soft selection with
feathering, Grow, Border and Smooth,
alpha channels, Quick Mask, Bézier paths, and many undos (only the 64-pixel
tiles a change touched are kept). Its native files (.rpd) keep all of
that; PNG, JPEG and BMP are read and written (`openImage`, `saveFlat`), and
`retroui/photofiles` reads and writes PSD and the other formats.
`retroui/photopaint` paints on them: soft or hard brushes of any size,
angle and roundness (or cut from the image), the airbrush, pencil,
eraser, rubber stamp, smudge, blur and sharpen, dodge, burn and sponge,
the paint bucket, gradients, lines with arrowheads, type. `retroui/photofx`
has over 45 filters (Gaussian Blur, Unsharp Mask, Motion Blur, Twirl,
Shear, Lens Flare, Emboss, Extrude, Crystallize...) and the color
adjustments (Levels, Curves, Color Balance, Hue/Saturation by color range,
Selective Color, Variations, Replace Color...), each with a preview.
`retroui/photodevelop` makes a photo's everyday corrections in one go, as
camera raw programs do: white balance, exposure, contrast, highlights,
shadows, whites, blacks, clarity, dehaze, vibrance, saturation, noise
reduction, sharpening, vignette and grain, with Auto and presets; and
Auto Tone / Contrast / Color, Shadows/Highlights, Vibrance, Exposure,
Photo Filter, Black & White and Channel Mixer. `retroui/photosmart` has the
smart tools, all worked out on the device: Content-Aware Fill, the
healing tools (Spot Healing, Healing Brush, Patch), red eye, Select
Subject and Select Sky, Content-Aware Scale and enlarging with Preserve
Details. `retroui/photowarp` has Liquify, Lens Correction and Straighten.
Type layers stay editable: `retroui/textengine` sets styled text in any
font of the system (tracking, kerning, leading, scales, caps, super- and
subscript, underline; paragraphs aligned and justified, indented; Arabic
and other right-to-left text; warps such as Arc, Flag and Fisheye; text
along a path), and `retroui/photostyles` gives layers their styles (drop
and inner shadows, glows, bevel and emboss, satin, overlays, strokes).
`retroui/photoshapes` makes shape layers (rectangles, rounded rectangles,
ellipses, polygons and stars, lines with arrowheads, 19 custom shapes, any
SVG path; combined, subtracted, intersected; filled with a color or a
gradient and stroked inside, centered or outside, solid or dashed) that
stay sharp at any size, and layers can be clipped to the one under them.
`retroui/photofiles` opens and saves PSD documents (.psd and .psb:
layers, groups, masks, vector masks, shapes, clipping, adjustment and fill
layers, layer styles) and exports to JPEG, PNG, PNG-8, GIF, TIFF, Targa
and BMP with their options. A big one is held once while it opens: the
file's bytes let go once read, a layer as big as the canvas given to the
document as it is, the merged picture not read when there are layers (a
40 MB file of five layers: 1.0 s and 340 MB at the most, from 2.1 s and
844 MB in 0.70); `readPsd(data, layerPixels = false)` reads a preview's
merged picture alone, in a quarter of the time. `retroui/photoinks` models printing inks for
the CMYK mode, Proof Colors and the gamut warning, with Lab, duotones and
Multichannel images (each channel an ink of its own -- RGB's become cyan,
magenta and yellow --; one deleted in Channels takes its ink out; saved as
Photoshop's Multichannel documents, opened from them).
Brushes have dynamics (jitter, scattering, flow, color) and symmetry, and
`retroui/filterfactory` runs filters written as formulas, kept as plug-ins -- and reads the
1994 Filter Factory's own (.afs, .pff) and the .8bf plug-ins it made, on every system
(`readFactoryFile`). The photographers' plug-ins are built in: control points, looks put
one over another and kept as recipes, black and white as the darkroom made it, film, luminosity
masks (`retroui/photolooks`); light and lens, projections (a little planet, a panorama made a
cube's faces, Droste), pictures made from nothing (a planet, stars and nebulae, fractals, noise),
pixel sorting, low poly, comic ink, and effects on a layer's shape -- chrome, glass, fire,
icicles, fur, melting, shattering (`retroui/photorender`). Other programs' filter plug-ins (.8bf)
are named on every system and run on Windows (`retroui/pshost`), G'MIC's filters when `gmic` is
installed (`retroui/gmicbridge`), and the presets one has from them -- a raw developer's .xmp,
actions, layer styles, custom shapes, .3dl tables -- are read (`retroui/otherpresets`). The
drawing tools extend, trim, take a point out keeping the curve, draw tangent arcs and circles
through three points, slide a shape until it touches, pack circles into a shape, recolor shapes
and make vector halftones (`retroui/vectorplus`); arrows are dragged straight, as arcs, loops,
steps, an S, bent, elbows, zigzags or by hand, their heads, taper and line set, kept with the
layer to change later (`retroui/arrowtool`); a calendar, Gregorian or Hijri, in English or
Arabic (`retroui/calendarmaker`), citations and a bibliography (`retroui/citations`) and a book
as a flipbook web page (`retroui/flipbook`) are made from a few lines.
`retroui/photowidgets` shows
a document (zoom 1:16 to 16:1, rulers, marching ants; drawn from smaller
copies when zoomed out) and has the editor's controls: the color picker,
the curves and levels editors, brush and swatch grids, layer rows.

All of it runs on every core (`retroui/parallel`): a 24 megapixel photo
opens, blurs, sharpens and develops in about a second.

![examples/photo.nim: Retro Atelier, an elliptical selection colorized with Hue/Saturation](../photo.png)

```nim
import retroui/[photo, photopaint, photofx, photodevelop]
let d = openImage("cat.png")
d.setSelection(d.ellipseMask(80, 40, 360, 280))
d.feather(8)
d.beginStep("Hue/Saturation")                    # one undo step
d.applyFilter(0, hueSaturation(40, 25, 0, colorize = true))
d.endStep()
d.saveFlat("cat-sepia.jpg", "jpg", 90)

# a dull photo made right: Auto, then a little more of everything
let p = openImage("beach.jpg")
var s = autoDevelop(Img(w: p.w, h: p.h, px: p.layer.px))
s.clarity = 20
s.dehaze = 10
p.applyFilter(developMargin(s), develop(s))
```

`examples/photo.nim` is **Retro Atelier 5.20.0** (Retro Photo until 5.0: its modules, documents and package id keep that name), a studio for
pictures, drawings and pages in the manner of the programs of 1994: the toolbox, the tabbed floating palettes (Brushes
and Options; Picker, Swatches and Scratch; Layers, Channels and Paths;
Info; Commands; Navigator, History and Actions; Properties), an options
bar, document windows, every menu of the time and its dialogs -- and
what a photo editor has since: layer groups, Smart Objects and Smart
Filters, Warp and Puppet Warp, the Blur Gallery, Select and Mask,
Content-Aware tools, Photomerge, Merge to HDR, Sky Replacement, actions
and Batch, color profiles, raw photos (DNG), saving in the background.
Since 3.6: documents in tabs, the status bar of today's image editors,
Preferences in pages, today's keys (or 1994's, or your
own), brush presets in folders with Brush Settings and tips from 1 to
5000 pixels, the standard preset files (.aco, .ase, .acv, .alv, .grd,
.pat, .abr), 16 bits a channel, autosave and recovery, recent files and
workspaces. Since 3.7: the canvas and the window drawn by the GPU when
there is one, the transform box on the Move tool (type stays
type), held keys (Space, Ctrl, Alt), Place Into (a picture inside type or
a frame), gradient masks, the Type Mask tool, Remove Background, the Object
Finder, Refine Hair, CMYK/Lab/Bitmap images from New, Color Settings and
Color Libraries (.acb books). Since 3.8: today's toolbar (one column,
grouped tools that open when held, Shift+letter to go through a group, Edit
> Toolbar), the Polygonal Lasso, and big photos that move, transform and
adjust live (the view made from the layers at its own size while dragging).
Since 4.0: the Perspective Crop, Background Eraser, Color Replacement,
Freeform and Curvature pens, Star and Spiral shapes; Illustrator's path
operations (Merge Shape Components, Offset Path, Outline Stroke, Simplify);
Neural Filters; Save Adobe PDF for the web, print or a press (up to 3500
ppi, CMYK, marks and bleed, type and shapes as outlines) and PDF
Presentation; PDF, Illustrator, PostScript and EPS files opened; Arabic set
on the canvas with kashida; Get Google Fonts; documents that come back at
the next start. Since 4.1: a faster engine (composite, open and save about
twice as fast), panels docked as in today's editors (`retroui/dock`), documents
as tabs filling the workspace (windows of their own, MDI, as an option), a
status bar under each picture, Adjustment Presets, Clarity, Dehaze and
Grain, Layer Cleanup, Harmonize, Colorize, Content-Aware Expand, artboards
(since 5.17.2 as the drawing program has them: pages of the canvas the
document keeps, not layers -- the artwork goes with the one it is on;
the Artboard tool's handles, Alt+drag for a copy, Window > Artboards,
Rearrange All, Artboard Options' presets and marks; since 5.18 as pages:
`<#>` their numbers, facing pages in spreads, placed beside, over or under
one another and snapped, the artwork moved between them, page numbers,
PDF and print as pages, spreads or the whole canvas; diagrams -- a family tree, a tree of
dots, a timeline, a numbered list, a note, a title -- typed in two languages and placed as shapes
and type, and File > New Carousel's bilingual slides with their page numbers; type measured in
points at the document's resolution, as the photo program does), the Frame tool, the Triangle, the Magnetic Lasso, Dynamic Text, RTL/LTR and
kashida lengths, and the selection tools as today's (a drag inside moves
the outline). Since 4.2: the Filter Gallery (30 filters) with Oil Paint, Lighting
Effects, Fibers, Displace and Smart Sharpen (`retroui/photoartistic`), 109
custom shapes in 12 sets with Live Shape properties, the Slice, Note and
Count tools, and the toolbar docked at the left with the panels' header. Since 4.3:
32 Bits/Channel (HDR: Radiance and PFM files, HDR Toning), press-ready PDF
(PDF/X, printer's marks, bleed, type kept as editable text), Arabic
justified by the scribes' kashida rules with the tashkeel kept, text in
columns and flowing between boxes. Since 4.4: 16 bits a channel kept through filters,
adjustments, transforms and the composite; CMYK by any ICC profile; OpenType shaping
(FreeSerif built in), variable fonts, the OpenType, Character Styles and Paragraph Styles
panels; editable type and Smart Objects in PSD, layered TIFF; WebP, OpenEXR, camera
raw (NEF, ARW, CR2, ORF, RW2, PEF, RAF), HEIC/AVIF, SVG export; the Timeline (frame
animation, animated GIF and WebP); Rotate View, the Art History Brush, Vanishing Point;
scripts (File > Scripts); a pen's pressure and tilt; filters on the GPU; the interface
in Arabic, right to left. Since 4.5: File > New with presets and 23 templates, the
Assets window (free photos, icons, SVG, textures from open sources; the Retro Atelier
Library of brushes, patterns, gradients, styles and designs), Quick Actions, Share,
Image Processor, Contact Sheet, Crop and Straighten Photos, Match Color, Focus Area,
Before & After, QR codes, JPEG XL, SVG, CR3, layers composited on the GPU (the
Timeline and video left to the toolkit: `photoanim`, `media`). Since 4.6: pictures too
big to edit whole open as a smaller copy or a part of them (read a band at a time),
JPEG XL written lossy too, Pexels and Unsplash in the Assets window. Since 4.8: the Move
tool as today's editors have it (handles that light up and take the pointer from further away, the
pointer showing what a drag does, a double-click on type to edit it, the layers under the
pointer on a right click, Auto-Select by Layer or Group), Smart Guides, the Selection
Brush, the Adjustment Brush and Content-Aware Tracing (`retroui/edgetrace`), floating
images kept on top, the panels' side sized from its edge. Since 4.9: lines with arrowheads and other
ends that stay lines (their ends dragged with the Move tool), Image Size in pixels, percent, inches,
centimeters, millimeters, points or picas with a link for the proportions, Esc letting go of what is
under way, File > Save as PDF. Since 4.11: SVG as a format of its own -- an .svg opens as
layers (its shapes as shape layers, its text as type that can be typed in, in its fonts, sizes,
colours and lines, along a path too; its pictures as layers of pixels; its named groups as
groups), File > New SVG Drawing starts one, File > Save writes it back (and Save As, Export As
and Save as PDF make a picture or a PDF of it, the vectors and the type kept in the PDF), and
what an SVG does not hold is said when it is saved. Since 4.12: the rest of SVG -- filters (a
plain shadow the layer's Drop Shadow, any other drawn as pixels), patterns as pattern fills,
masks and clip paths as layer masks, blending modes, groups with their opacity, hidden layers;
type with its outline (a Stroke; alone, with Fill at 0), its gradient, running down, each
letter where the file puts it; every layer effect, blending mode and adjustment layer kept in
the saved SVG for Retro Atelier to open again; File > Export > SVG, Type as Outlines. `examples/magazine.nim` makes a three-page
magazine with the engine, tool by tool.

Since 5.0 it lays out too: **File > New Book** makes a document of pages in one window -- single
or facing, bound on the left or (Arabic) on the right, with margins and columns, **master
pages**, **page numbers** (Layout > Page Numbers > Insert Page Number: digits, Arabic-Indic,
Roman, letters, abjad), text that **goes on from page to page** (Flow Onto the Next Page;
Autoflow adds the pages a long text needs) and **keeps out of pictures** (Window > Text Wrap, a
panel that applies as you change it: round a layer's box -- a placed picture's turned or slanted
box as it is --, round its shape (traced from its pixels or its edges, a threshold and an inset,
or a path you edit point by point: Edit as a Path), under it, or on in the next column -- the text
flowing round it while you drag it, its boundary outlined, its offsets dragged by their handles; its offsets on each side
in the rulers' unit; on both sides, one, the side with more room, toward or away from the spine;
the text inside it instead; the shortest piece of a line set beside an object, so no word is left
alone there; kept in Object Styles and in IDML; a shape drawn with the Pen at Opacity 0 is a
wrap of any outline). The **Pages** panel turns, adds, copies and removes pages; the book
is one file (.rpb) and one PDF, type as type -- all its pages, a range, or as spreads (File > Save as
PDF). A picture goes **into a frame** with File > Place Into Frame, with File > Place when a photo
placeholder is picked (the templates' frames are; a double-click or a tap does it too), and the
picked layers with Layer > Put Inside. Type, a shape or a placed picture drawn out
past the spine **goes on, on the facing page** (one object on both pages). **Window > Workspace** sets the panels and tools
out for Photo, Drawing or Layout. Arabic is set finer: the room between words, the tashkeel in
a colour of its own, raised or hidden, **lists** (Paragraph > List: bullets of any shape, numbers
in digits, Arabic-Indic, Roman, letters or abjad) and **Type > Word Shapes** -- the font's other shapes of
the word selected, each drawn, a click to have it. **Drop caps** (Paragraph: so many lines,
so many letters) and a **baseline grid** (Document Setup; Paragraph > Align to baseline grid)
set a page as a magazine is set, and boxes snap to a page's margins, columns and grid. **File >
New Book** and **New Drawing (SVG)** open with presets and templates by kind: a novel, an Arabic
book, a magazine, infographic cards; a logo, a poster, a business card, an app icon.
**Image > Image Trace** makes a picture vector shapes (presets, a preview, Save as SVG), **Type
> Convert to Shape** makes type shapes, and **Make Blend** puts the shapes between two (their
steps and colors eased apart). **Type > Insert Table** sets a text box as a table (nine themes,
header rows, stripes, lines, padding, widths; Tab goes from cell to cell); **Layout > Insert
Chart** and **Insert Map** place charts (columns to radar, nine themes) and maps (ten regions,
three projections, seven themes) as shapes and type, made again by **Edit Chart or Map**.
Character gives **Arabic and Latin each a font** of its own (style, size, raise, color,
tracking). **Layer > More Shapes** has twenty shapes that keep their settings (**Shape
Options**); **Layer > Fitting** fits a picture to the shape or type it is clipped to; **Path
Operations > Shape Builder** joins and takes away regions, **Freeform Gradient** puts colors at
points. **Layout** also has **Photo Grid**, **Resize for** (a design at many sizes), **Brand
Kit**, **Recolor Design**, **Check Document**, **Export** (PDF, JPEG or PNG; pages or spreads;
a range) and **Save Book as IDML**; an .idml opens as a book, and Save As writes .ai. **Type >
Text Effects** has eight looks. Since 5.3 a page is set as the layout program sets it:
**footnotes and endnotes**, a **table of contents** and an **index** (Layout; dots to their page
numbers), **tab stops** (Window > Tabs: left, right, centre, on a decimal point, with leaders; mirrored
for Arabic; Shift+Tab a Right Indent Tab), **tables with real cells** (Type > Table: cells merged,
several paragraphs in one, each cell's fill, sides, inset, vertical place and turned text; rows at least
or exactly so tall; header and footer rows repeated in each box a long table goes on into; Table and Cell
Styles; right to left; in IDML), English
**hyphenation**, objects **anchored to text**, **Edit > Find/Change** (words or GREP patterns, in
a text, the page or the book) and the **Story Editor**, **Layout > Data Merge** (a design and a
CSV: a page a row), and text frames as there: text that does not fit is overset, **Type > Text
Frame Options** sizes a box to its text (**Auto-Size**), and a box picked shows its **in and out
ports** -- click the out port, then another box (or where there is none), and the text goes on
there; a threaded port, then the box at the other end, breaks the thread. **View > Perspective
Grid** draws one or two vanishing points with their walls and floor: the Shape tools draw on the
plane picked in its widget, and **Layer > Perspective > Attach to Active Plane** lays a shape or
what is painted on it. **Path Operations > Apply Brush to Path** draws a path with artwork (Art,
Pattern, Scatter) and **Gradient Mesh** bends colors over a grid; the Character panel has
**Ligatures** and Type has **OpenType**. Since 5.4 the three programs stand side by side: the
photo program's **Average, Box, Shape, Smart and Lens Blur**, the Filter Gallery's Fresco, Neon
Glow, Glass, Chalk & Charcoal, Glowing Edges and the rest, the **Light** adjustment layer,
**Pattern Overlay**, **Matting**, **Pattern Preview** and the **Pixel Grid**; the drawing
program's tools in the toolbar's Vector group (Group Selection, the Magic Wand and Lasso for
shapes, the **Paintbrush** with calligraphic and art brushes, the **Blob Brush**, Smooth, Path
Eraser, Join, Eraser, Scissors, Knife, the **Width** tool, Arc, grids, Flare, **Mesh**,
Perspective Selection), the **Appearance** panel's fills and strokes and live **Distort &
Transform**, **Warp** and **Repeat**; and the layout program's text -- the **Paragraph
Composer**, **Justification**, **Keep Options**, **Span Columns**, Balance Columns, Inset
Spacing and Vertical Justification, each paragraph in a format of its own, **Next Style**,
**nested and GREP styles**, **Object Styles**, **Check Spelling** and Dynamic Spelling (the
phone's own checker on Android and iOS), **text
variables**, **hyperlinks and cross-references**, **bookmarks**, **Place Linked**, the **Links**
panel and **File > Package**; nested line styles, type on a perspective plane, **Graphic
Styles**, Round Corners and Scribble, **Replace Spine**, the **Shape Builder tool**, artboard
options, **Gradient Feather**, tangent and perpendicular Smart Guides, layers renamed by what
they hold, Data Merge into files, **Roman Hanging Punctuation** and **Optical Margin
Alignment**, hyphenation in English, French, German, Spanish, Italian, Portuguese and Dutch,
**Find/Change** for glyphs and objects with saved queries, masters based on masters, the
**Hijri date** and dates in Arabic as text variables, and Check Document's Arabic checks. Since
5.6 it prints and publishes as the layout program does -- **Separations Preview**, **Overprint
Preview**, spot inks and the **Ink Manager**, a **tagged PDF** with each picture's alt text, PDF
**forms, buttons and page transitions**, **EPUB** and **Publish as Web Page** -- with **Flex
Layout**, paragraph shading and borders, **conditional text**, **track changes** and notes, and
**equations**; it has the drawing program's **Global Edit**, **Envelope Distort**, **Live
Paint**, **Intertwine** and **Pattern Options**, the photo program's **Relight** (its lights
dragged on the image, no AI), **Remove with its shadow**, **Upscale** and each layer's size, and
the quick-design programs' **Mockups**, **Styles** and font pairs, **Tidy Up**, **Lift
Subject**, templates with photo placeholders and an **AI service of your own** that runs the
app's commands (shown first, nothing sent before you set one) -- since 5.10 also **the device's
own model**, offline, and **Shorten to Fit** for overset text; since 5.11 **models trained for
pictures** on the device -- U-2-Net for Select Subject and Remove Background, Depth Anything for
Depth Blur, Lens Blur and Relight, PaddleOCR for **Text in Picture** (Arabic too). Since 5.7 **several layers
picked** are shown as each program shows them -- a photo: one box with handles round them all;
a drawing: each object's outline in its layer's color with its anchor points; a page: each
frame's edge -- and transformed, deleted, duplicated and set together (each as what it is:
`retroui/photowarp`'s `LayerShot`, `shotsOf`, `carryShots`, `putDownShots`); a long press
picks them by touch; layers have the drawing and layout programs' colors (`Layer.label`,
`LayerColors`, kept in PSD). The
layers are mixed, blurred and resized four or eight pixels at a time (`retroui/simd`, AVX2
where the processor has it), the layers under the one painted on kept mixed (painting over nine
layers six times sooner), idle layers kept small in memory; the kit draws the screen, opens
JPEGs and saves PNGs eight or sixteen pixels at a time (`retroui/simdkit`: a JPEG opened 1.6
times sooner, a PNG saved 1.4 times sooner, the same bytes). The engine for all of it is the
kit's (`retroui/photobook`, `retroui/textengine`, `retroui/imagetrace`, `retroui/photovector`,
`retroui/layouttemplates`, `retroui/infographics`, `retroui/liveshapes`, `retroui/idml`,
`retroui/preflight`, `retroui/booklists`, `retroui/hyphenate`, `retroui/textsearch` (its
Arabic folding in `retroui/textfold`),
`retroui/datamerge`, `retroui/perspectivegrid`, `retroui/pathbrush`, `retroui/photoblurs`,
`retroui/pathtools`, `retroui/liveeffects`, `retroui/hijri`, `retroui/simd`, `retroui/inks`,
`retroui/photoseps`, `retroui/mathtype`, `retroui/flexlayout`, `retroui/publish`,
`retroui/photopublish`, `retroui/vectormake`, `retroui/photorelight`, `retroui/mockups`,
`retroui/designstyles`, `retroui/aiconnect`, `retroui/quran`, `retroui/geopatterns`,
`retroui/proctexture`, `retroui/lorem`, `retroui/photomore`, `retroui/diagrams`, `retroui/photolooks`,
`retroui/photorender`, `retroui/vectorplus`, `retroui/arrowtool`, `retroui/calendarmaker`, `retroui/citations`,
`retroui/flipbook`, `retroui/peres`, `retroui/pshost`, `retroui/gmicbridge`, `retroui/otherpresets`), for any app. From today's photo,
drawing and layout programs (Retro Atelier 5.16, `retroui/photomore`): Shake Reduction
(`estimateShake`: the shake found from the picture's cepstrum; `shakeReduction`: taken out by
Richardson-Lucy along it), Adaptive Wide Angle, Bilateral Blur, Multi Band Sharpen, Texture Detail,
Ambient Occlusion, Glitch, Flame, Tree, Picture Frame, Color Grading and Split Toning as
adjustment layers with numbers (`paramAdjust`), Channel Inversion, Mixed Light Correction, Tone
Compression and Stretch, SDR to HDR (`sdrToHdrDeep`), masks from a range of lightness or hues
(`luminosityMask`, `hueRangeMask`, `compoundMask`), stars stacked (`astroStack`, lined up by
`phaseShift`; `removeGradient`), 360 views (`equirectView`, `equirectApply`) and a relief as a
mesh (`heightfieldMesh`); letters turned one by one (`CharStyle.rotation`), Type on a Path's
effects (`TextData.pathEffect`), Area Type's frame (`WrapOptions.frameOf`), ten more live shapes
and the Scatter chart. From the Affinity apps (Retro Atelier
5.15): Procedural Texture (formulas per channel with noise, cells and waves, twelve presets),
G2 curves (`smoothCurvature`), a freeform gradient spread by diffusion (`ShapePaint.diffuse`),
Constraints for what is on an artboard (`Layer.pins`, `pinnedBox`), Symbols kept alike
(`makeSymbol`, `insertSymbol`, `keepSymbols`) and an isometric grid (`isometric`):

```nim
import retroui/[photo, photopdf, textengine]
let d = newDoc(800, 1000, 0xFFFFFFFF'u32)
var t = newText("Results\nThe year in numbers ...\nSee page <ref:results>.", defaultStyle())
t.boxW = 600; t.boxH = 800; t.columns = 2
var head = t.para
head.spanAll = true                                             # across both columns
head.keepWithNext = 2                                           # never alone at a column's foot
head.styleName = "Heading"
t.setParaFmt(0, 0, head)                                        # this paragraph only
t.changeParas(8, 8, proc (p: var ParaStyle) =                  # justified, the whole paragraph weighed
  p.align = justifyLeft
  p.composer = cpParagraph)
t.restyle(0, 7, proc (s: var CharStyle) = s.link = "=results")  # a destination
t.vjust = vjCenter                                              # up and down in the box
let L = d.addTextLayer(t)
d.objectStyles.add objectStyleOf(L, "Report box")               # an Object Style from its look
d.bookmarks.add DocBookmark(title: "Results", dest: "results")  # the PDF's outline
d.savePdf("report.pdf", pdfPreset(ppPrint))                     # links and bookmarks in it
```

```nim
import retroui/[photo, photobook, photopdf, textengine]
let b = newBook(bookSetup(148, 210, dpi = 150, facing = true))    # A5, facing pages
let m = b.addMaster("A")
var folio = newText("<#>", defaultStyle(), 0, 0)                  # the page's number
discard b.masterDoc(m, psRight).addTextLayer(folio)
b.setMaster(0, m.id)
let d = b.doc(0)                                                  # a page: a document
let story = d.addTextLayer(b.boxed(newText(longText), 0))         # in its margins
let picture = d.addLayer("Picture")                               # ... paint on it, then:
picture.wrap = 2                                                  # text keeps out of its shape
d.rewrap()
echo b.autoflow(0, story), " pages added"                         # until all of it is set
discard b.syncSpread(1)                                           # what reaches past the spine: on the facing page too
b.saveBook("novel.rpb")
b.saveBookPdf("novel.pdf", pdfPreset(ppPress))
b.close()
```

```nim
import retroui/[photo, photoshapes, photovector, imagetrace, textengine]
let r = traceImage(pic.px, pic.w, pic.h, tracePreset(tp6Colors))  # a picture as vector shapes
for s in r.shapes: discard d.addShapeLayer(ShapeData(path: s.path, fill: solidPaint(s.color)))
writeFile("traced.svg", tracedSvg(r))
for s in textShapes(title.text): discard d.addShapeLayer(s)       # type made shapes
for s in blendShapes(a.shape, b.shape, colorSteps(a.shape, b.shape)): discard d.addShapeLayer(s)
var t = newText(story, defaultStyle(), 40, 40)
t.boxW = 400; t.boxH = 600
t.para.dropLines = 3                                               # a drop cap three lines tall
t.gridStep = 14; t.gridStart = 40                                  # its lines on a baseline grid
```

```nim
import retroui/[photo, photoshapes, photobook, textengine, infographics, liveshapes, idml, preflight, svgimport, diagrams]
var t = newText("Name\tQ1\tQ2\nNorth\t120\t140\nSouth\t90\t95", defaultStyle(), 40, 40)
t.boxW = 500; t.boxH = 200
t.table = tableTheme("Striped Blue")                               # a table: rows, tabs between cells
discard t.sortTable(1, descending = true)                          # its body by the second column
t.splitCell(0, 0, across = false)                                  # a cell split in two, side by side
t.spans[0].style.arabicFont = ScriptFont(family: "Amiri", scale: 1.1)   # Arabic in a font of its own
discard d.addTextLayer(t)
let (labels, series) = chartData("Name,Q1,Q2\nNorth,120,140\nSouth,90,95")
let c = ChartSpec(kind: ckColumn, title: "Sales", labels: labels, series: series, theme: "Ocean",
                  w: 1800, h: 1200)                                # its text as big as it: chartTextSizes(c)
discard d.placeSvg(chartSvg(c), rect(40, 300, 600, 400))          # shapes and type layers
let m = MapSpec(region: "Gulf", theme: "Sand", projection: "Mercator", values: mapValues("OM, 5\nQA, 3"))
discard d.placeSvg(mapSvg(m), rect(40, 750, 600, 400))
discard d.addShapeLayer(ShapeData(path: liveShapePath(defaultParams(lsStar), 0, 0, 200, 200)))
var tree = defaultDiagram(dkTree)                                  # retroui/diagrams: a family tree...
tree.data = "الآرامية | Aramaic\n  * النبطية | Nabataean\n    * العربية | Arabic\n  ~ السريانية | Syriac"
discard d.placeDiagram(tree, rect(40, 1200, 900, 0))               # ... boxes, lines and type in a group
let slides = newCarousel(defaultCarousel())                        # 8 bilingual slides, "٣ / ٨" on each
discard b.exportBook("book.pdf", BookExport(kind: exPdf, pages: "1-4", spreads: true))
b.saveBookIdml("book.idml")                                        # for the page layout program
for it in b.preflight(300): echo it.page + 1, ": ", it.message    # Check Document
```

```nim
import retroui/[photo, photobook, photoshapes, textengine, booklists, textsearch, datamerge, charts, perspectivegrid, pathbrush]
var t = b.boxed(newText(story, defaultStyle()), 1)
t.insertNote(120, "Where the number came from.")                  # a footnote at the box's foot
t.para.hyphenate = true                                            # words broken at a line's end ...
t.spans[0].style.lang = "fr"                                       # ... in French (de, es, it, pt, nl too)
t.para.hyphWord = 7                                                # ... only words of 7 letters or more
t.para.hyphLimit = 2                                               # ... no more than 2 lines in a row
t.para.ruleBelow = ParaRule(on: true, weight: 2, offset: 6)       # a line under the paragraph
t.opticalMargin = true                                             # punctuation hung out of the edges
t.autoSize = asHeight                                              # the box as tall as its text
let s = d.addTextLayer(t)
discard d.threadText(s, d.addTextLayer(nextBox))                   # what does not fit goes on there
discard b.threadPages(1, s, 4, laterBox)                           # ... or on another page
discard d.addTextLayer(tocText(b.tocEntries(@["Chapter"]), "Contents", defaultStyle(), 400))
discard d.addTextLayer(indexText(b.indexEntries(@["Muscat", "Sohar"]), "Index", defaultStyle(), 400))
echo t.changeIn("(\\d+) km", "$1 kilometres", patterns = true), " changed"   # GREP
let card = merged(design, readCsv("people.csv"), row = 0, pictures = loadIt)   # Data Merge
discard design.exportRows(readCsv("people.csv"), "cards", "png", column = "Name") # a PNG a row
discard d.addTextLayer(newText("<hijri> -- <date:ar>", defaultStyle()))          # ٧ جمادى الآخرة ١٤٤٨ هـ
let g = defaultGrid(d.w, d.h)                                      # two vanishing points
var sh = d.current.shape
sh.path = sh.path.ontoPlane(g, ppLeft)                             # laid on the left wall
d.setShape(d.current, sh)
let rope = brushedPath(line, builtinBrush("Chain", width = 16))    # a path drawn with artwork
discard d.addShapeLayer(ShapeData(path: rope, fill: solidPaint(ink)))
```

```nim
import retroui/[photo, photoshapes, photopdf, textengine, inks, mathtype, publish, photopublish, vectormake, photorelight, mockups, designstyles]
d.spotInks.add spotInk("Gold", 0xFFD4AF37'u32)                   # a spot ink: a plate of its own
var gold = solidPaint(0xFFD4AF37'u32)
gold.spot = "Gold"
let logo = d.addShapeLayer(ShapeData(path: rectPath(40, 40, 240, 120), fill: gold))
logo.attrs.alt = "The company's logo"                              # for screen readers
var o = pdfPreset(ppPress)
o.tagged = true                                                    # its parts in reading order
d.savePdf("card.pdf", o)
var t = d.current.text
t.track = true
t.trackedInsert(5, " new", t.styleAt(5), "Sultan")                 # kept as a change, by who
t.acceptChanges()
d.setText(d.current, t)
let m = setMath("x = \\frac{-b \\pm \\sqrt{b^2 - 4ac}}{2a}", 48)  # an equation: shapes
writeFile("book.epub", epubOf(pubDocOf(@[d])))                     # an e-book
publishSite(pubDocOf(@[d]), "site")                                # a web page that fits a phone
d.updateComposite()
let mug = makeMockup(mkMug, d.compCopy, d.w, d.h)                  # the design on a mug
discard d.applyStyle(builtInStyles()[0])                           # a palette and a font pair
d.upscaleDoc(2)                                                    # twice as big, its edges sharp
```

```nim
import retroui/[adobefiles, photobrushes]
let swatches = readAco(readFile("Pastels.aco"))         # (name, color) pairs
writeFile("Pastels.ase", writeAse(swatches))
let curves = readAcv(readFile("Contrast.acv"))           # a curve a channel
let presets = defaultPresets()                           # 32 brushes in 4 folders
let pic = strokePreview(presets[0], 200, 40)             # as the Brushes palette shows it
```

```nim
import retroui/[photo, photomerge, rawphoto, iccprofile]
let pano = photomerge(@[left, middle, right], amPerspective)   # layers and their blending masks
let hdr = exposureFusion(@[dark, normal, bright])
let raw = readDng(readFile("IMG_0042.dng"))                  # light, white balanced
let img = developRaw(raw, Develop(exposure: 50))             # +0.5 stop, before 8 bits
var px = img.px
convertPixels(px, displayP3Profile(), srgbProfile())
```

```nim
import retroui/[photo, photofiles, photosvg, svgimport]
let d = openPicture("poster.svg")              # layers: shapes, type, pictures, groups, masks, shadows
for L in d.layers:
  if L.isText: echo L.name, ": ", L.text.plainText
writeFile("poster-2.svg", d.svgOf())           # and back: paths, text, pictures, groups, masks, filters
writeFile("poster-print.svg", d.svgOf(outlines = true))      # the type as paths: no fonts needed
echo d.svgOwn                                  # kept for Retro Atelier alone (a bevel, an adjustment layer...)
echo d.svgLosses                               # what the SVG does not hold at all
let thumb = rasterizeSvg(readFile("poster.svg"), 256, 256)   # or just a picture of it: filters, patterns, text
```

```nim
import retroui/[webp, gifanim, exr, core, lang_ar]
var frames: seq[tuple[px: seq[uint32]; delayMs: int]]
for (bmp, ms) in decodeWebpFrames(readFile("spin.webp")): frames.add (bmp.px, ms)
writeFile("spin.gif", encodeGifFrames(240, 240, frames))      # an animated GIF
let light = readExr(readFile("sky.exr"))                      # floats, brighter than white
setUiLanguage("ar", @toolkitArabic)                           # the toolkit in Arabic, right to left
```

## Following a tutorial

Retro Atelier 4.9 is laid out as today's image editors are, so their tutorials
work step by step, in a 1994 window: the menus have today's names and
places (Image > Adjustments > Curves, Edit > Free Transform, Edit >
Transform > Flip Horizontal, Layer > New > Layer, Select > Modify > Feather,
Filter > Camera Raw Filter, View > Show > Grid), the panels are in Window A
to Z (Adjustments, Brushes, Channels, Character, Clone Source, Color,
Glyphs, Gradients, Histogram, History, Info, Layer Comps, Layers, Navigator,
Paragraph, Paths, Patterns, Properties, Shapes, Styles, Swatches, Tool
Presets), the tools have their names and letters (the Ruler and Straighten
Layer, the Color Sampler, the Magic Eraser among them), the keys are
today's (Ctrl+T, Ctrl+J, Ctrl+Shift+N, Shift+F6, Ctrl+Alt+F...), and Free
Transform keeps the proportions as it has since 2019. **Edit > Search**
(Ctrl+F) finds any command, panel or tool by name; the **Contextual Task
Bar** under the image offers the next steps. With the Retro Atelier 1994 key
set (Preferences > Tools) the menus are 1994's.

On a phone held upright Retro Atelier 4.10 is laid out for one hand: the
picture fills the screen between a bar at the top (the menus behind one
button, Undo, Redo, Open, Save, the pictures open) and the tools in rows
at the bottom (held, a group's other tools); Layers, Options, Color,
Adjust, Brushes and History slide up under the picture, two fingers zoom
and move it, and a picture shared from another app opens in it ("Edit in
Retro Atelier"). A tablet, or the phone turned, keeps the desktop's
workspace. The kit's menu bar goes onto a second row when its menus do
not fit in one.

![Retro Atelier 3.9: Histogram, Adjustments, Styles and Layer Comps panels, the Contextual Task Bar](../photo-cc.png)
