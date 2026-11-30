# Files

[The guide](../controls.md) · Before: [Phone controls](phone-controls.md) · Next: [Charts](charts.md)

What a file manager, an Open dialog or a photo app is made of
(`retroui/filewidgets`). Folders are listed on another thread and pictures
decoded there, so a folder of 50,000 files opens at once. The pictures here
show a sample home folder.

## fileList

The items of a `FolderModel` as rows with columns (`fvDetails`), large icons (`fvIcons`, pictures as thumbnails) or tiles. Selecting, sorting, renaming (F2), type-ahead and drag and drop come with it.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![fileList, normal](../controls/filelist-normal.png) | ![fileList, touch screen](../controls/filelist-touch-screen.png) | ![fileList, dark scheme](../controls/filelist-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![fileList, keyboard focus](../controls/filelist-keyboard-focus.png) |

```nim
var folder = newFolderModel(getHomeDir() / "Documents")

let ev = fileList(folder, fvDetails, height = 180)
if ev.activated:
  if ev.item.isDir:
    folder.open(ev.item.path)
  else:
    discard openFile(ev.item.path)
```

**API**

```nim
proc fileList*(m: FolderModel; view = fvDetails; thumbnails = true; bigIcons = true;
               tapActivates = false; checkboxes = false; height = -1;
               iconSize = 0; dragDrop = true): FileListEvent
```

The items of `m` as rows with columns (`fvDetails`), large icons
(`fvIcons`, `iconSize` design pixels; pictures as thumbnails decoded
in the background) or tiles. Click, Ctrl+click, Shift+click, a
selection rectangle, arrows, type-ahead and (on phones) check boxes
select; double click, Enter or (with `tapActivates`) a tap activates;
headers sort; F2 or a slow second click edits a name. With `dragDrop`,
the selection can be dragged (onto folders here, in another list, in
a `folderTree`, a `pathBar`...), and files dragged here are reported
in `drop`. `height` in pixels (-1: the room left). `fvColumns`:
`fileColumns`.

```nim
proc newFolderModel*(path = ""; showHidden = false): FolderModel
```

A model, listing `path` if given.

```nim
proc fileIcon*(f: FileItem; size = 16): Icon
```

`fileGlyph` as an icon `size` logical pixels square.

## fileList: large icons

The same list as icons; pictures show as thumbnails, decoded in the background.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![fileList: large icons, normal](../controls/fileicons-normal.png) | ![fileList: large icons, touch screen](../controls/fileicons-touch-screen.png) | ![fileList: large icons, dark scheme](../controls/fileicons-dark-scheme.png) |

```nim
var pics = newFolderModel(getHomeDir() / "Pictures")

discard fileList(pics, fvIcons, height = 180)
```

## folderTree

The places of the device (home, documents, drives) and your favorites, each opening into its folders. Files can be dragged onto them.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![folderTree, normal](../controls/foldertree-normal.png) | ![folderTree, touch screen](../controls/foldertree-touch-screen.png) | ![folderTree, dark scheme](../controls/foldertree-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![folderTree, keyboard focus](../controls/foldertree-keyboard-focus.png) |

```nim
var treeFolder = getHomeDir() / "Documents"

let ev = folderTree(treeFolder, [getHomeDir() / "Documents" / "Invoices"],
                    rows = 10)
if ev.picked:
  discard
```

**API**

```nim
proc folderTree*(selected: var string; favorites: openArray[string] = [];
                 showHidden = false; rows = -1;
                 extra: openArray[tuple[label, glyph, id: string]] = [];
                 padding = 0): FolderTreeEvent {.discardable.}
```

The places of the device (home, documents, storage, drives...) and
`favorites`, each opening into its folders (read when opened). Files
can be dragged onto its folders (a closed one opens when a drag rests
on it). `picked` when the user picked a folder: `selected`. `extra`
nodes come first (`("This device", nfDesktop, "::device")`); picking
one sets `selected` to its id. `padding`: room inside its frame.

## placesView

"This device": the places and your favorites as tiles with how full their disks are. The folder clicked, else "".

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![placesView, normal](../controls/placesview-normal.png) | ![placesView, touch screen](../controls/placesview-touch-screen.png) | ![placesView, dark scheme](../controls/placesview-dark-scheme.png) |

```nim
let f = placesView([getHomeDir() / "Documents" / "Invoices"])
if f.len > 0:
  discard
```

**API**

```nim
proc placesView*(favorites: openArray[string] = []; height = -1; key = ""): string
```

"This device": the places (home, documents, storage, drives) and the
`favorites` as tiles with how full their disks are; the folder
clicked, "" if none.

## filePreview

The details pane: the file the mouse rests on, else the one selected, else the folder -- its picture or the start of its text, its size and dates, Open, Share and Properties.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![filePreview, normal](../controls/filepreview-normal.png) | ![filePreview, touch screen](../controls/filepreview-touch-screen.png) | ![filePreview, dark scheme](../controls/filepreview-dark-scheme.png) |

```nim
var preview = newFolderModel(getHomeDir() / "Pictures")
preview.selectAfterLoad([getHomeDir() / "Pictures" / "Beach.png"])

discard filePreview(preview)
```

**API**

```nim
proc filePreview*(items: openArray[FileItem]; folder = ""; folderStats =
                  (files: 0, folders: 0, bytes: 0'i64); buttons = true;
                  height = -1): PreviewEvent
```

The details pane: for one item its picture (decoded in the background)
or the start of its text, its size (a folder's is measured as you
look), dates and kind, and Open / Share / Properties; for several
items their count and size; for none the `folder` and `folderStats`.
Tall, the picture is above the details; wide (under a list on a
phone), at their left.

```nim
proc filePreview*(m: FolderModel; buttons = true; height = -1;
                  followHover = true): PreviewEvent
```

The details pane of `m`: the item the mouse rests on (`followHover`),
else what is selected, else the folder.

## pathBar

The folder as a row of its folders, as in Explorer: click one to go there, the arrow after it for its folders; a click on the empty part turns it into a box to type a path.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![pathBar, normal](../controls/pathbar-normal.png) | ![pathBar, touch screen](../controls/pathbar-touch-screen.png) | ![pathBar, dark scheme](../controls/pathbar-dark-scheme.png) |

More states:

| Mouse over |
|---|
| ![pathBar, mouse over](../controls/pathbar-mouse-over.png) |

```nim
discard pathBar("/home/sultan/Documents/Reports/2026")
```

**API**

```nim
proc pathBar*(path: string; key = ""; editNow = false; w = 0): PathBarEvent
```

The folder `path` as a row of its folders, as in Windows Explorer:
click one to go there, click the arrow after it for a menu of the
folders in it, "<<" for the folders that do not fit, drop files on one
to move them there (`ev.go` / `ev.drop`); a click on the empty part, or
`editNow` (F4, Alt+D, Ctrl+L), turns it into a box to type a path in,
with the folders that match suggested. `key` tells several apart.

## driveBar

The drive buttons of File Manager: the places, and your favorites.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![driveBar, normal](../controls/drivebar-normal.png) | ![driveBar, touch screen](../controls/drivebar-touch-screen.png) | ![driveBar, dark scheme](../controls/drivebar-dark-scheme.png) |

More states:

| Mouse over |
|---|
| ![driveBar, mouse over](../controls/drivebar-mouse-over.png) |

```nim
discard driveBar(getHomeDir(), [getHomeDir() / "Documents"])
```

**API**

```nim
proc driveBar*(current: string; favorites: openArray[string] = [];
               extra: openArray[tuple[label, glyph, id: string]] = [];
               key = ""): DriveBarEvent
```

The drive bar of the 1990s file managers, for today's places: a strip
of small buttons (home, documents, downloads, the disks and cards,
the `favorites`, the `extra` ones such as the trash), the one holding
`current` framed. A click goes there; files dropped on one go there.
It scrolls (the wheel, a finger) when it does not fit.

## filePicker

A modern Open and Save dialog (the whole screen on a phone): places, a path bar, the folder, a preview of the file, and for saving a name. `patterns` limits the files shown; `fmFolder` picks a folder.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![filePicker, normal](../controls/filepicker-normal.png) | ![filePicker, touch screen](../controls/filepicker-touch-screen.png) | ![filePicker, dark scheme](../controls/filepicker-dark-scheme.png) |

```nim
var pickOpen = true
var picked = getHomeDir() / "Pictures"

if filePicker(pickOpen, picked, fmOpen, ["*.png", "*.jpg"]):
  discard
```

**API**

```nim
proc filePicker*(open: var bool; path: var string; mode = fmOpen;
                 patterns: openArray[string] = []; title = ""; preview = true): bool
```

A modern Open / Save dialog while `open` (the whole screen on a
phone): places, a path bar, the folder as a list (listed in the
background, folders first, natural order), and for saving a name. True
once, with `path` set, when the user picks a file. `patterns` limits
the files shown (`["*.png", "*.jpg"]`). `fmFolder` picks a folder
instead: only folders are shown, and Choose takes the one selected (or
the one open). With `preview` (opening) the file picked -- or the one
the mouse rests on -- is shown beside the list (under it on a phone):
its picture or the start of its text, its size and dates. It starts
where `path` is -- but not in a phone app's cache, where the files other
apps hand it are copies: in the user's Pictures then (with Android's
access to the user's files; without it, in the app's own folder, with a
line asking for it). Places (the star) goes to the phone's storage and
its folders, a desktop's home, its folders and drives.

```nim
proc pickerFolder*(): string
```

The folder the file picker (`filePicker`) shows now -- or is listing, to show next; ""
when none is open.

## trashList

The system's trash: what was deleted, from where and when, with Restore, Delete forever and Empty the trash.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![trashList, normal](../controls/trashlist-normal.png) | ![trashList, touch screen](../controls/trashlist-touch-screen.png) | ![trashList, dark scheme](../controls/trashlist-dark-scheme.png) |

```nim
var trashBin = block:
  var t = newTrashList()
  t.reload()
  t

let te = trashList(trashBin, height = 180)
if te.changed:
  discard
```

**API**

```nim
proc trashList*(t: TrashList; height = -1): TrashEvent
```

The trash: its items (name, where they were, when deleted, size) with
Restore, Delete forever and Empty the trash. Files dropped on it go to
the trash (reported in `changed`).

```nim
proc newTrashList*(): TrashList
```

An empty trash list (fill it with `reload`).

## propertiesDialog

The properties of files and folders: where they are, their size (folders are measured while it is open), dates, permissions, a file's colour tags and its checksums (CRC-32, MD5, SHA-1, SHA-256, SHA-512: `retroui/digest`, worked out on a thread when asked, with a box to compare one pasted).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![propertiesDialog, normal](../controls/properties-normal.png) | ![propertiesDialog, touch screen](../controls/properties-touch-screen.png) | ![propertiesDialog, dark scheme](../controls/properties-dark-scheme.png) |

```nim
var propsOpen = true
let budget = listFolder(getHomeDir() / "Documents").filterIt(
    it.name == "Budget 2026.csv")

propertiesDialog(propsOpen, budget)
```

**API**

```nim
proc propertiesDialog*(open: var bool; items: openArray[FileItem]): bool {.discardable.}
```

The properties of `items` while `open`: location, size (folders are
measured while it is open), what they contain, dates, permissions,
where a link goes, its colour tags (`tagPicker`), and a file's
checksums -- CRC-32, MD5, SHA-1, SHA-256, SHA-512, worked out on a
thread (`retroui/digest`) -- with a box to paste one into and compare.
True the frame it closes.

## Colour tags

The Finder's seven colour tags. `setFileTags` puts them on a file -- kept with it where the system keeps tags (Linux's `user.xdg.tags`, the Finder's own), and in the kit's list, which is all Windows and the phones have --; the file list shows them as dots after a name (and at an icon's corner); `tagPicker` picks them (Properties has it), `tagItems` tags the selection, `taggedFiles` finds the files with one (Retro Files' Go > Tagged).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![Colour tags, normal](../controls/filetags-normal.png) | ![Colour tags, touch screen](../controls/filetags-touch-screen.png) | ![Colour tags, dark scheme](../controls/filetags-dark-scheme.png) |

```nim
let tagDir = sampleRoot / "Trip"
createDir(tagDir)
for n in ["Tickets.pdf", "Hotel booking.txt", "Packing list.md", "Map.png",
          "Budget.csv"]:
  writeFile(tagDir / n, n & "\n")
  setLastModificationTime(tagDir / n, fromUnix(1793097000))
setFileTags(tagDir / "Tickets.pdf", {ftRed, ftOrange})
setFileTags(tagDir / "Hotel booking.txt", {ftGreen})
setFileTags(tagDir / "Budget.csv", {ftBlue, ftPurple, ftGray})
var tagFolder = newFolderModel(tagDir)
var pickTags = {ftRed, ftOrange}

discard fileList(tagFolder, fvDetails, height = 150)
row:
  label "Tags:"
  if tagPicker(pickTags):
    tagFolder.tagItems(tagFolder.selectedPaths, ftRed, ftRed in pickTags)
```

**API**

```nim
proc setFileTags*(path: string; tags: set[FileTag]): bool {.discardable.}
```

Gives `path` the colour tags `tags` (none: takes them off): with the file where the system
keeps them -- other tags it has (a Finder tag of the user's own) stay --, and in the kit's own
list, which `taggedFiles` reads. True when the system kept them with the file. On the window's
thread.

```nim
proc fileTags*(path: string): set[FileTag]
```

The colour tags of `path`: those the system keeps with it (`systemTags`), else the kit's own
list's (Windows, phones). On the window's thread.

```nim
proc taggedFiles*(tag: FileTag): seq[string]
```

The files and folders with `tag` the kit knows of -- tagged with `setFileTags`, or seen with it
in a listing --, by name; those gone or no longer tagged are left out (and forgotten).

```nim
proc tagItems*(m: FolderModel; paths: openArray[string]; tag: FileTag; on: bool)
```

`tag` put on each of `paths` (`on`), or taken off (`setFileTags`: with the file where the
system keeps tags, and in the kit's list); the list shows it at once.

```nim
proc tagPicker*(tags: var set[FileTag]; key = "tags"; enabled = true): bool {.discardable.}
```

The seven colour tags as discs in a row, each put on or taken off with a click (a ring
round those on); true when one changed. `fileTags`, `setFileTags` keep them. `enabled =
false` (0.89): shown pale, taking nothing -- nothing chosen to tag, say.

```nim
proc tagColor*(t: FileTag): Color
```

The colour a tag is drawn in (the Finder's).

## fileList: groups, a column of your own

The Details view in groups that fold, each under its header -- by kind, date, size or tag (`setGroups`; a click on a header folds it, `foldAllGroups` folds them all or opens them all) --, and a column of the app's own after the others (`extraTitle`, `extra`: a version control's status, as Retro Files' Git column).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![fileList: groups, a column of your own, normal](../controls/filegroups-normal.png) | ![fileList: groups, a column of your own, touch screen](../controls/filegroups-touch-screen.png) | ![fileList: groups, a column of your own, dark scheme](../controls/filegroups-dark-scheme.png) |

```nim
let groupDir = sampleRoot / "Projects"
createDir(groupDir)
for n in ["Budget 2026.xlsx", "Plan.md", "Notes.txt", "Todo.txt", "Logo.png",
          "Cover.png"]:
  writeFile(groupDir / n, n & "\n")
  setLastModificationTime(groupDir / n, fromUnix(1793097000))
createDir(groupDir / "Drafts")
setLastModificationTime(groupDir / "Drafts", fromUnix(1793097000))
var groupFolder = newFolderModel(groupDir)
groupFolder.setGroups(grKind)
groupFolder.extraTitle = "Git"
groupFolder.extra = proc (f: FileItem): string =
  if f.name == "Plan.md":
    "M"
  elif f.name == "Logo.png":
    "?"
  else:
    ""
var groupsFolded = false

discard fileList(groupFolder, fvDetails, height = 240)
if not groupsFolded and not groupFolder.loading and groupFolder.items.len > 0:
  groupsFolded = true
  groupFolder.folded.incl "PNG Image"
```

**API**

```nim
proc setGroups*(m: FolderModel; by: FileGroups)
```

Puts the items in groups by kind, date, size or tag (`grNone`: none), each under a header in
the Details view; a click on a header folds it.

```nim
proc foldAllGroups*(m: FolderModel)
```

Every group folded, or all open again when they all were (Ctrl+Shift+G).

## quickLook

Quick Look, as the Finder has it (rustyfiles' DirectLook): Space (`quickLookKey`) opens the current item large over the window -- a picture as big as the window lets it be, the start of a text, a folder measured --; Left and Right go to the one before or after it, the selection following; Space or Esc closes it.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![quickLook, normal](../controls/quicklook-normal.png) | ![quickLook, touch screen](../controls/quicklook-touch-screen.png) | ![quickLook, dark scheme](../controls/quicklook-dark-scheme.png) |

```nim
var qlFolder = newFolderModel(getHomeDir() / "Pictures")
qlFolder.selectAfterLoad([getHomeDir() / "Pictures" / "Beach.png"])
var qlOpen = true

discard fileList(qlFolder, fvDetails)
if quickLookKey():
  qlOpen = not qlOpen
discard quickLook(qlFolder, qlOpen)
```

**API**

```nim
proc quickLook*(m: FolderModel; open: var bool;
                viewer: proc (f: FileItem; h: int): bool = nil): PreviewEvent {.discardable.}
```

Quick Look (the Finder's, rustyfiles' DirectLook): while `open`, the current item of `m`
large over the window -- a picture as big as the window lets it be, the start of a text, a
folder measured --, with Open, Share and Properties (the event). Left and Right (Up and Down)
go to the item before and after it, the selection following; Space, Esc or its close button
close it. Open it with Space (`quickLookKey`). `viewer(f, h)`: the app's own for the kinds
it shows -- a video playing, a sound, a PDF's pages --, drawn `h` high; true when it showed
`f` (else the picture or the details).

```nim
proc quickLookKey*(): bool
```

Space pressed and not taken by anything else this frame (a text box, a list's type-ahead):
what opens `quickLook` -- call it after the file list. Uses the key.

## runJobDialog

Runs a copy, move, delete or zip job a slice a frame with a progress box, and asks Replace, Keep both or Skip when a name is taken (as in the pictures).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![runJobDialog, normal](../controls/runjob-normal.png) | ![runJobDialog, touch screen](../controls/runjob-touch-screen.png) | ![runJobDialog, dark scheme](../controls/runjob-dark-scheme.png) |

```nim
var copyJob = newJob(jkCopy, [getHomeDir() / "Documents" / "Letter.txt"],
                     getHomeDir() / "Documents" / "Projects")

if copyJob != nil and runJobDialog(copyJob, "Copying"):
  copyJob = nil
```

**API**

```nim
proc runJobDialog*(job: FileJob; title: string): bool {.discardable.}
```

Runs `job` a slice a frame with a progress box (Cancel stops it) and,
when a name is taken, asks "Replace / Keep both / Skip" (for all the
others too if wanted). True once the job is over (done or cancelled).

```nim
proc newJob*(kind: JobKind; sources: openArray[string]; dest = "";
             onConflict = cfAsk): FileJob
```

A job; call `run` every frame until its `state` is not `jsRunning`
(`jsAsking`: answer with `resolve`). Copy and move put the `sources`
into the folder `dest`; zip writes the archive `dest`; unzip extracts
the archive `sources[0]` -- a zip, or a tar (.tar, .tar.gz, .tgz) --
into the folder `dest`.

## textFileView, hexFileView

A text file of any size, its lines counted a few milliseconds a frame while the first are shown; and any file as hex, read as it is shown.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![textFileView, hexFileView, normal](../controls/textfileview-normal.png) | ![textFileView, hexFileView, touch screen](../controls/textfileview-touch-screen.png) | ![textFileView, hexFileView, dark scheme](../controls/textfileview-dark-scheme.png) |

```nim
var letter = openTextFile(getHomeDir() / "Documents" / "Letter.txt")
var letterHex = openHexFile(getHomeDir() / "Documents" / "Letter.txt")
var lineSel = 0
var hexSel = 0

textFileView(letter, lineSel, height = 110)
hexFileView(letterHex, hexSel, height = 110)
```

**API**

```nim
proc textFileView*(t: TextFile; sel: var int; numbers = true; height = -1;
                   w = 0): LineViewEvent {.discardable.}
```

The lines of a `TextFile` (any size): its lines are counted a few
milliseconds a frame while the first ones are shown already.

```nim
proc hexFileView*(h: HexFile; sel: var int; height = -1; w = 0): LineViewEvent {.discardable.}
```

Any file as hex dump lines (read as they are shown).

```nim
proc openTextFile*(path: string): TextFile
```

Opens `path`; its lines are found by `index` (raises IOError).

```nim
proc openHexFile*(path: string): HexFile
```

Opens `path` to show as hex, 16 bytes a line (raises IOError).

## pictureBox

A picture file as a control: busy dots while it is decoded, an icon if it cannot be.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![pictureBox, normal](../controls/picturebox-normal.png) | ![pictureBox, touch screen](../controls/picturebox-touch-screen.png) | ![pictureBox, dark scheme](../controls/picturebox-dark-scheme.png) |

```nim
row:
  pictureBox(getHomeDir() / "Pictures" / "Beach.png", w = 140, h = 100)
  pictureBox(getHomeDir() / "Pictures" / "Sunset.png", w = 140, h = 100)
```

**API**

```nim
proc pictureBox*(path: string; w = 0; h = 0; stamp = 0'i64; frame = true)
```

A picture as a widget, `w` x `h` (0: the room there is): busy dots
while it is decoded, an icon if it cannot be.

## storageDialog

On Android, the dialog that asks the user to let the app reach the shared storage (`askStorage`). Draw it every frame with the other dialogs; elsewhere it draws nothing.

*It shows only on Android.*

```nim
storageDialog()
```

**API**

```nim
proc storageDialog*()
```

The dialog of `askStorage` (draw it every frame, with the others).

```nim
proc askStorage*(app, why: string; then: proc () = nil): bool
```

True when the user's files can be used now (always, but on Android
without "All files access"). Else opens `storageDialog`, which asks
for it and explains `why`; `then` runs when the user goes on without
it (to work in the app's own folder).

---

[The guide](../controls.md) · Before: [Phone controls](phone-controls.md) · Next: [Charts](charts.md)
