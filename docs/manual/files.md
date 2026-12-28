# Files

Files read, copied and watched in the background, the file controls, Retro Files.

[The manual](README.md) · before: [Desktop apps and windows](desktop.md) · next: [Maps, 3D, canvas and games](maps-canvas-3d.md)

```nim
for f in listFolder(dir): echo f.name, " ", sizeText(f.size), " ", kindName(f)
if specialFile("/dev/ttyS0"): echo "a device or a pipe: not a file to read (also f.special)"
let job = newJob(jkCopy, @["a.txt", "photos"], "/backup")   # also jkMove, jkDelete,
while job.state == jsRunning: job.run(12)                   # jkZip, jkUnzip, jkMeasure
# job.progressOf, job.conflict + resolve(cfReplace / cfSkip / cfKeepBoth), cancel()

zipFolder("photos", "photos.zip"); extractZip("photos.zip", "out")
let pic = loadPicture("IMG_0001.jpg", 1600, 1600)   # PNG, JPEG (baseline, progressive,
drawBitmap(rect(10, 10, 160, 120), pic)              # EXIF turned), BMP; more on phones
let poster = decodeJpeg(data, scale = 2, format = bfRgb565)   # two bytes a pixel
drawBitmapCover(card, poster)                        # filling the card, its shape kept
```

A picture only drawn -- a poster, a backdrop -- can be kept in half the memory as `bfRgb565`
(`toFormat(b, bfRgb565)`, `decodeJpeg(format = bfRgb565)`), and a mask or a shade in a quarter as
`bfAlpha8` (drawn in its `ink`); `bitmapBytes(b)` says what one takes. They are for drawing
(`drawBitmap`, `drawBitmapCover`, on the CPU and the GPU alike); `toFormat(b, bfArgb32)` gives
the kit's other tools one they read.

An app's own pictures -- icons, backgrounds, a game's sprites -- can be kept as ETC2 (0.99.22,
`retroui/etc2`): `etc2Of(b)` makes one `bfEtc2` (half a byte a pixel, opaque) or `bfEtc2Alpha` (a
byte a pixel, with EAC alpha), an eighth or a quarter of its pixels' memory, about 35 to 40 dB
from the picture. The GPU keeps the blocks as they are where it reads ETC2 (OpenGL ES 3, OpenGL
4.3, Vulkan with `textureCompressionETC2`: phones, most PCs' drivers -- `gpuReadsEtc2()`); else
they are decoded once, as the GPU would (the decoder gives Mesa's pixels bit for bit), and on the
CPU a block is read where it is drawn. `tools/etc2pack.nim` writes a picture as a KTX file
(`--alpha`, `--opaque`), and `loadPicture` reads one as it is; `ktxBytes`, `readKtx`, `isKtx` in
code. `RETRO_ETC2=0` has the GPU sent decoded pixels.

File jobs work in slices so the window stays alive, never follow links
out of a folder they delete, refuse to copy a folder into itself, and
leave no half-written file when cancelled. `jkUnzip` extracts tar
archives too (.tar, .tar.gz, .tgz: `retroui/tar` reads them, links left
out); `retroui/apkinfo`'s `readApk` reads an Android package's name,
version, permissions and icon without installing it.

Slow work goes to worker threads, and big files are read a window at a
time:

```nim
let t = folderAsync(dir)                  # or pictureAsync(path, 1600, 1600)
for r in finished():                      # every frame: what is done
  if r.ticket == t: items = r.items       # (pictures: r.toBitmap)
discard pictureAsync(path, 800, 800, onDone = proc (r: var TaskResult) =
  photo = r.toBitmap)                     # or a callback, on the UI thread

# what is drawn every frame never asks a disk itself: a network drive that is not
# connected, a cloud folder, would hold the window for as long as it took to answer
let space = later(akDiskSpace, dir, freshMs = 3000)       # known at once, asked on a thread
if space.known and space.value.len == 2: label space.value[0] & " bytes free"
if askNow(akExists, typed, waitMs = 1500).value == @["d"]: go(typed)   # the user asked: a short wait
# (networkDisk(path): on a disk that may keep one waiting -- a share, a folder a program makes up)

var log = openTextFile("huge.log")        # opens at once, any size
textFileView(log, sel)                    # lines counted a few ms a frame
hexFileView(openHexFile("app.bin"), sel)  # any file as hex, read as shown
```

## Files on screen

`retroui/filewidgets` has what a file manager, an Open dialog or a photo
app is made of:

```nim
var folder = newFolderModel(getHomeDir())        # listed on a worker thread
app "Files", 900, 600:
  sidePane(true, previewW, previewH):            # beside, or under on phones
    let ev = fileList(folder, fvIcons)           # or fvDetails; thumbnails
    if ev.activated and ev.item.isDir: folder.open(ev.item.path)
  do:
    let p = filePreview(folder)                  # picture or text, sizes...
    if p.open: openFile(p.item.path)
```

- `FolderModel`: `open`, `goBack`, `goForward`, `goUp` (the folder you
  were in stays selected), `reload`, `setFilter`, `search` (through the
  subfolders, a few milliseconds a frame; on a network's disk on threads), `patterns` (`["*.png"]`),
  natural sorting, a selection (`marked`, `selectedItems`, `selectAll`),
  `makeFolder`, `makeFile`, `rename`, and it lists the folder again when
  another program changes it. The old listing stays until the new one is
  there, so a slow folder never blanks the window.
- `fileList`: details (sortable, resizable columns, rename in place) or
  icons with picture thumbnails; empty, searching and "reading..." states.
- `filePreview`: the details pane -- the picture (decoded in the
  background) or the start of a text, size, what a folder holds
  (measured as you look), dates, picture size, Open / Share / Properties.
- `folderTree`: places (home, documents, storage, drives) and favorites.
- `cachedPicture`, `drawPicture`, `pictureBox`: pictures decoded on
  worker threads and kept up to a memory budget (`PictureCache`).
- `runJobDialog(job, "Copying")`: runs a file job with its progress box
  and asks "Replace / Keep both / Skip"; `propertiesDialog`; `filePicker`.
- `fileGlyph`, `fileIcon`: an icon and a color for each kind of file.
- `quickLook(folder, open)`, `quickLookKey()`: Space shows the file large
  over the window, Left and Right go through the folder with it open.
- Colour tags (`retroui/files`): `fileTags`, `setFileTags`, `taggedFiles`
  -- kept with the file in Linux's `user.xdg.tags` and the Finder's own,
  else in the kit's list --; the list draws them as dots, `tagPicker`
  picks them, `tagItems` tags the selection.
- Checksums (`retroui/digest`): CRC-32, MD5, SHA-1, SHA-256, SHA-512 in
  one reading of a file on a thread (`newFileHashJob`), `sameHash` for one
  pasted; `propertiesDialog` has them. `FileJob.verify` reads each copy
  back (from the disk on Linux and Android).
- Copies (`retroui/files`): `FileJob.parallel` copies many small files at
  once on worker threads; with `FileJob.journal` a copy or a move cut
  short -- the app closed, the device off -- is in `interruptedJobs()` the
  next time, `resumeJob` goes on with it (what was copied whole is left)
  and `forgetJob` lets it go; a copy keeps the files' colour tags
  (`copyFileTags`).
- The Details view in groups that fold (`setGroups(m, grKind)`: by kind,
  date, size or tag; a click on a header folds it, `foldAllGroups`), and a
  column of the app's own (`m.extraTitle`, `m.extra`: Retro Files' Git
  status). `quickLook(m, open, viewer = ...)`: the app's own viewer for
  the kinds it plays. A rename by a pattern: `changeAll` (`retroui/textsearch`,
  `$1` a group) and `batchNames(change = ...)`.
- `retroui/textfold`: `foldedText`, `foldedHas` -- the filter and the
  search find names as people type them ("sarki" finds "Şarkı", Arabic
  with or without its marks). `typedPath`: `~`, `$NAME`, `%NAME%`.
- `fileList` views: `fvDetails`, `fvTiles` (icon, name, kind, size) and
  `fvIcons` at any `iconSize`; Ctrl + the wheel reports `ev.zoom` so the
  app can step through sizes. Hovering a row highlights it, and after a
  short rest `filePreview(m, followHover = true)` shows that item.
  Dragging from the empty part draws a selection rectangle.
- Drag and drop: rows and tiles drag as `"files"`; folders in the list,
  in `folderTree`, on `tabStrip` tabs and on the folders of `pathBar` take
  them, and each reports a `FileDrop` (`paths`, `into`, `copy` when Ctrl
  is held). `jobFor(drop)` makes the move, copy or trash job and
  `runJobDialog(job, jobTitle(job.kind))` runs it. On touch screens a
  finger held on a file until its menu opens, then moved, drags it.
- `pathBar(path)`: the folders as buttons, as in Windows Explorer: a
  click on one goes there, the arrow after each drops a menu of the
  folders in it, "<<" lists the folders that do not fit; a click on the
  empty part, or `editNow` (F4, Alt+D, Ctrl+L), turns it into a box with
  the subfolders suggested.
- `placesView`: "This device" -- places and favorites as tiles with how
  full their disks are.
- The trash: `moveToTrash`, `trashItems`, `restore`, `deleteForever`,
  `emptyTrash` (the freedesktop.org trash on Linux and Android, the
  Recycle Bin on Windows, ~/.Trash on macOS) and `trashList`, a widget
  with Restore, Delete forever and Empty the trash. `jkTrash` jobs.
- Undo: `remember(job)` after a job (or `remember(UndoStep(...))` after
  a rename); `canUndo`, `undoLabel`, `undo()` moves things back.
- `driveBar(current, favorites)`: the drive buttons of the 3.1 File
  Manager (places and favorites), taking drops.
- A folder not shown yet comes in two steps: the names at once, then the
  sizes and dates (`listFolder(dir, quick = true)` gives `stub` items),
  so thousands of photos on a phone's shared storage show without
  waiting.

**Other apps' files** (`retroui/docfs`). On Android, an app's files are
its own; one that shares them offers a documents provider. Termux does,
for its home, and Retro's file parts treat it as a folder:
`/data/data/com.termux/files/home` is listed, opened, copied to and
from, moved, zipped, renamed and deleted like any other (the `v...`
procs -- `vIsDir`, `vOpen`, `vWalk`, `vMove`... -- go through the provider
there and to the disk elsewhere; the file jobs use them). Until the user
allows it, a `FolderModel` showing it has `needsAccess`, and `fileList`
offers "Allow access", which opens the system's folder picker at
Termux's home (`askAccess`), asked once. `localCopy` gives viewers a
file to read. Inside Termux itself its files are simply files, and
"Termux home", "Termux system" and "Shared storage" are among the places.
The parts any app can use for this:

```nim
# drag and drop of anything
if dragStarted: startDrag("cards", [cardId], label = "1 card")
case dropTarget(lane, "cards")          # dsOver: draw it highlighted
of dsDropped: moveCard(ui.drag.items, laneId)
else: discard

# files dropped from Explorer, Nautilus... (Windows, X11): attach them
for path in fileDropTarget(attachmentsBox): attach(path)
# ... and dragged out to them (Windows, X11, macOS): made only once dragged
fileDragSource(iconRect, proc (): seq[string] = @[saveToTemp(att)])

let t = tabStrip(names, cur, closable = true, addButton = true)  # browser tabs
if t.closed >= 0: names.delete(t.closed)
toast("Copied 12 items", title = "Files")    # a yellow Windows 95 balloon
```

## Retro Files

`examples/filemanager.nim` (about 2,100 lines: the rest is the toolkit's)
is **Retro Files 3.9.0**, a complete file manager in the manner of the Windows 98
Explorer -- the Standard Buttons with their labels under the icons (View >
Toolbars > Text Labels), the Address bar, View as Web Page (the folder's
name large and the selection described at the left), Large and Small icons,
List (small icons in columns, scrolled sideways), Details, Tiles, Columns (each folder of the way a column, as Finder has it,
with type-ahead and the picked file's preview), Arrange Icons, Explorer Bar >
Folders, Tools > Find (F3),
Folder Options, the zone in the status bar -- and what one does today:
tabs (Ctrl+T, Ctrl+W, drag files onto a tab) -- or each folder in a
window of its own, as the 3.1 File Manager had them (View > Folders in
Windows: Cascade, Tile, Always on Top) -- two panes side by side
(F9, F6 to switch, copy or move to the other pane), drag and drop
between lists, the tree, tabs and the path bar (Ctrl copies), a
path bar whose folders are clicked or dropped down as in Explorer and
that takes a typed path with suggestions (F4, Alt+D, Ctrl+L), "This device"
with how full each disk is, the trash with restore (Delete moves there,
Shift+Delete deletes for good), undo of renames, moves, copies, new items
and trashing (Ctrl+Z), Edit > Paste Shortcut (a link to each item copied,
"Shortcut to ..."), details, tiles and five icon sizes (Ctrl + the
wheel), a selection rectangle, a preview that follows the mouse, file
name extensions shown or hidden, copy speed and time left,
folder tree with places and favorites, the 3.1 drive bar, picture
thumbnails, pixel icons, a tab menu (duplicate, close the others, move to
the other pane), the middle button opening a folder in a new tab, the
mouse's back and forward buttons, a selection bar on phones, Termux's
home folder (after "Allow access"), a preview
pane (the picture or the start of a text,
size, contents of folders, picture size, Open / Share / Properties; under
the listing on phones), natural sorting ("photo 2" before "photo 10"),
multi-select (check boxes on phones), cut / copy / paste in the background
with progress and "Replace / Keep both / Skip", rename in place (F2),
delete, new folders and files, zip and extract, search in the folder or
all its subfolders, properties with folder sizes and permissions, viewers
for text of any size (with editing and saving for small ones), Markdown
(preview and source), pictures (next / previous, fit / 1:1, a slide show),
PDF documents (pages drawn as you scroll, zoom, a page box), videos and
sounds (with the folder's sounds as a play list), zip archives and hex,
pictures of PDFs and videos in the lists, renaming many by a pattern,
Select Matching, Duplicate, Open Terminal Here, open with and share, a Settings dialog in tabs (look, sizes,
the font -- FreeSans, FreeSerif, FreeMono, the system's or a font file --, smooth scrolling, thumbnails,
preview, single tap, confirm delete, start folder, Termux access), an
About box that fits any screen, mouse hover, and settings that stick.

New in 3.9, more of what rustyfiles does well: **many small files copied at once** on worker
threads (`FileJob.parallel`); a copy or a move **cut short goes on** where it was -- the app asks
as it starts (`FileJob.journal`, `interruptedJobs`, `resumeJob`); a copy keeps the files' colour
tags; **Quick Look plays** videos and sounds and shows a PDF's pages (`quickLook`'s `viewer`);
**File > Sessions** keeps the open tabs by a name; **View > Group By** kind, date, size or tag, the
groups folding (`setGroups`); **View > Git Status**, a column and the branch in the status bar
(`extraTitle`, `extra`); each folder keeping its own view when asked (Folder Options); Rename's
"Find is a pattern" (`changeAll`).

New in 3.8, what [rustyfiles](https://github.com/gelenmedya/rustyfiles) does well, in the kit:
**Quick Look** -- Space shows the file large, Left and Right go through the folder with it open
(`quickLook`); **colour tags**, the Finder's seven, kept with the file where the system keeps
them (Linux's `user.xdg.tags`, the Finder's own) and in the kit's list elsewhere -- dots after a
name, File > Tags, Go > Tagged, Properties (`fileTags`, `setFileTags`, `taggedFiles`,
`tagPicker`); **checksums** in Properties -- CRC-32, MD5, SHA-1, SHA-256, SHA-512 on a thread,
with a box to paste one into and compare (`retroui/digest`); Folder Sizes as a **map** of
rectangles; File > Reopen Closed Tab (Ctrl+Shift+T), Copy as Path (Ctrl+Shift+C); copies **read
back** to check them (Folder Options > Work: `FileJob.verify`); and names found as people type
them -- "sarki" finds "Şarkı", Arabic with or without its marks (`retroui/textfold`).

New in 3.5: an app's package (.apk) opens to its icon, name, version,
package, the Android versions it runs on, its permissions, activities and
services (`retroui/apkinfo`), and on Android **Install** hands it to the
system's installer; tar archives (.tar, .tar.gz, .tgz) open as zip files
do and extract (`retroui/tar`); web pages, fonts (a sample sheet of the
face), 3D models (glTF, GLB, OBJ, STL: turned with the mouse), spreadsheets
(.xlsx, .csv, .tsv: a sheet at a time) and mail (.eml: its header, its
text, its attachments) open inside; one **details pane** at the left
(View > Explorer Bar > Details, Alt+P) in place of Preview and View as Web Page; and on
Android, files shared from another app wait in a bar until **Save here**
copies them into the folder open.

New in 3.1: very big pictures (gigapixel scans, huge maps) are shown and
thumbnailed a band at a time (`retroui/bigpicture`), and in Arabic a line
that mixes Arabic with numbers reads right to left. New in 3.0: thumbnails of almost every picture (camera raw photos by
their own previews, PSD and Retro Atelier documents, SVG, JPEG XL,
WebP, TIFF, EXR, HEIC/AVIF) **kept on disk**, so a folder of photos opens
at once the second time; **smart memory** -- the pictures kept are a share
of the device's memory and are let go when it runs short or the app goes
to the background (`retroui/memwatch`, `retroui/thumbcache`); an **Arabic
interface** mirrored right to left; Tools > **Folder Sizes**; Copy To /
Move To Folder, Send To, Share; Help > **Report a Problem** (a fault no
longer closes the app). Its window does not wait for a disk: the tree, the
drives, the free space and the details pane are asked for on threads
(`later`), so a network drive that is not connected or a cloud folder
holds nothing up; a cloud file that is not on the disk (OneDrive's Files
On-Demand) is not fetched for a thumbnail or a preview. On Windows a
window that stops answering for five seconds writes which procs it was in
to the fault log (`retroui/hangwatch`), for Report a Problem to show.

Fast with big folders and big files: lists glide when scrolled (a flick
goes on, a tap stops it), folders are listed and pictures
decoded on worker threads (the window never waits), a 1 GB log opens at
once and its lines are counted while you read, zip files are read from
their directory only. On Android it asks for "All files access" and
starts in the internal storage; Back goes back through the folders, File
> Exit leaves.

```sh
nimble files                                                # desktop
retroapk examples/filemanager.nim --name:"Retro Files" --id:org.retro.files \
  --storage --icon:examples/assets/filemanager-icon.png --install
```

![Retro Files 2.0: the Standard Buttons with text labels, View as Web Page, the preview](../filemanager-98.png)

![Two panes, tabs and drag and drop](../filemanager-explorer.png)

![Viewing Markdown](../filemanager-markdown.png)
