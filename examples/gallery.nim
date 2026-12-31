## Every retro control in one window.
##
##   nimble gallery            (or: nim c -r examples/gallery.nim)
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, os, json, math, times]
import retroui
import retroui/[tilemap, system, capture, secrets, jobs, tray, motion, forcegraph, queries, terminal,
                floating, mediasession, canvas2d, hardware, shell, personal, lottie, memwatch]

const
  languages = ["English", "Deutsch", "Français", "Español", "Italiano",
               "Português", "Nederlands", "Svenska", "Suomi", "Dansk"]
  files = ["AUTOEXEC.BAT\t1 KB\t10/26/26", "CONFIG.SYS\t1 KB\t10/26/26",
           "README.TXT\t4 KB\t10/24/26", "GALLERY.NIM\t9 KB\t10/27/26",
           "RETRO.NIM\t1 KB\t10/27/26", "WIDGETS.NIM\t38 KB\t10/27/26",
           "CORE.NIM\t21 KB\t10/27/26", "GFX.NIM\t11 KB\t10/27/26",
           "FONT.NIM\t44 KB\t10/27/26", "ICONS.NIM\t4 KB\t10/27/26",
           "LICENSE\t2 KB\t10/27/26", "NOTES.TXT\t1 KB\t10/20/26"]
  palette = [color(0, 0, 0), color(128, 0, 0), color(0, 128, 0),
             color(128, 128, 0), color(0, 0, 128), color(128, 0, 128),
             color(0, 128, 128), color(192, 192, 192), color(128, 128, 128),
             color(255, 0, 0), color(0, 255, 0), color(255, 255, 0),
             color(0, 0, 255), color(255, 0, 255), color(0, 255, 255),
             color(255, 255, 255)]

var
  wellColor = color(0, 128, 128)
  priceLo = 50
  priceHi = 300
  tagList = @["nim", "retro"]
  tagText = ""
  acCity = ""
  volumeKnob = 60
  openSection = 0
  tab = (try: parseInt(getEnv("GALLERY_TAB", "0")) except ValueError: 0)
    ## the page shown first (GALLERY_TAB=10 starts on Records: for screenshots)
  name = "Untitled project"
  secret = "hunter2"
  copies = 2
  notes = "Windows 3.1 style widgets\nfor Nim, drawn by retro.\n\n" &
          "Fast, tiny, and pixel-\nidentical on Windows,\nmacOS and Linux.\n\n" &
          "Try the keyboard: Tab,\nAlt + underlined letters,\nF10, arrows, Space."
  autoSave = true
  showGrid = false
  backups = true
  size = 1
  volume = 40
  zoomLevel = 3
  scrollPos = 30
  lang = 0
  fileSel = 3
  progress = 0.62
  running = false
  boldOn = true
  italicOn = false
  scheme = 0
  showAbout = false
  showLook = false          # View > Appearance
  showConfirm = false
  showDelete = false
  status = "Ready"
  colorSel = 4

var
  wifi = true
  bluetooth = false
  period = 1
  stars = 4
  query = ""
  tags = @["nim", "retro", "ui", "android"]
  tagOn = @[true, false, true, false]
  pickColor = color(0, 128, 128)
  hour = 9
  minute = 30
  advancedOpen = false
  expert = false
  mdText = """
# Markdown

Text with **bold**, *italic*, ~~strike~~, `code` and a [link](https://nim-lang.org).

- [x] Headings, lists and task lists
- [ ] Tables, quotes and code blocks
- Nested lists
  1. one
  2. two

> A quote.

| File | Size |
|:-----|-----:|
| notes.txt | 1 KB |
| photo.png | 2 MB |

```nim
echo "Hello"
```

مرحبا **بالعالم** -- Arabic paragraphs read right to left.
"""

var
  orderCols = @[column("Order", 60, alRight), column("Customer", 150),
                column("Due", 84), column("Total", 90, alRight, editable = true)]
  orders = @[@["1001", "Al Noor Trading", "03/01/2026", "1,541.45"],
             @["1002", "Salalah Fisheries", "09/01/2026", "122.82"],
             @["1003", "Gulf Print House", "20/01/2026", "738.93"],
             @["1004", "Muscat Office Supply", "02/02/2026", "1,958.63"],
             @["1005", "Ibri Builders", "22/02/2026", "1,583.32"],
             @["1006", "Nizwa Dates Co.", "06/03/2026", "821.29"],
             @["1007", "Sohar Steel", "05/04/2026", "1,441.98"],
             @["1008", "Sur Boatworks", "04/05/2026", "769.30"],
             @["1009", "Al Noor Trading", "13/07/2026", "306.17"],
             @["1010", "Gulf Print House", "21/08/2026", "1,839.11"]]
  orderSel = 0
  orderSort = (col: 0, desc: false)
  treeSel = "Company/Sales/Invoices"
  open1, open2 = true
  open3 = false
  due = today()
  amount = 1234.5
  qty = 12
  city = ""
  cities = ["Muscat", "Salalah", "Sohar", "Nizwa", "Sur", "Ibri", "Barka",
            "Rustaq", "Bahla", "Khasab"]
  channels = ["Email", "Phone", "Post", "Fax", "Visit"]
  channelOn = @[true, false, true, false, false]
  sales = [12.0, 19, 8, 15, 22, 17]
  months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun"]

var
  notify = true
  syncEvery = 1
  brightness = 70
  step = 1
  page = 3
  navSel = 0
  phoneBars = false
  pickOpen = false
  picked = ""
  bannerShown = true
  lookOpen = false

# ---- the Files tab: the file widgets on a sandbox folder of their own -------------

var
  filesMode = 0
  sandbox = ""
  leftM, rightM, focusM: FolderModel
  boxSel = 0
  zoomStep = 1                 # Details, Tiles, Icons 48, 72, 128
  sideOn = true
  sideW = 230
  sideH = 170
  listsAt = 0
  placesAt = 0
  placesSel = ""
  fJob: FileJob
  galleryTags: set[FileTag]      # (the tags the picker shows: the selection's)
  galleryGroups = 0              # (None, Type, Date, Size, Tag)
  quickOn = false                # (Space: Quick Look)
  galleryProps = false
  galleryPropsItems: seq[FileItem]
  trash: TrashList

const
  boxNames = ["Inbox", "Archive", "Pictures"]
  zoomSteps = [(fvDetails, 0), (fvTiles, 0), (fvIcons, 48), (fvIcons, 72), (fvIcons, 128)]

const GalleryIconPng = staticRead("assets/gallery-icon.png")   ## (the About box's icon)

proc samplePicture(w, h, seed: int): Bitmap =
  ## A made-up photo: a gradient with bubbles.
  result = newBitmap(w, h)
  const bases = [(40, 110, 200), (200, 70, 60), (120, 60, 180), (30, 140, 90)]
  const dots = [0xFFFFD34E'u32, 0xFFFFFFFF'u32, 0xFF1B1B3A'u32, 0xFFFF8FA3'u32]
  let (r0, g0, b0) = bases[seed mod bases.len]
  for y in 0 ..< h:
    for x in 0 ..< w:
      let t = (x + y) * 70 div (w + h)
      result.px[y * w + x] = 0xFF000000'u32 or uint32(min(255, r0 + t)) shl 16 or
                             uint32(min(255, g0 + t)) shl 8 or uint32(min(255, b0 + t))
  var s = uint32(seed * 7919 + 13)
  template rnd(n: int): int =
    s = s * 1103515245'u32 + 12345'u32
    int((s shr 8) mod uint32(n))
  for k in 0 ..< 10:
    let cx = rnd(w)
    let cy = rnd(h)
    let rad = 8 + rnd(h div 4)
    let c = dots[rnd(dots.len)]
    for y in max(0, cy - rad) ..< min(h, cy + rad):
      for x in max(0, cx - rad) ..< min(w, cx + rad):
        if (x - cx) * (x - cx) + (y - cy) * (y - cy) <= rad * rad: result.px[y * w + x] = c
  result.changed()

proc makeSandbox(reset = false) =
  ## A few folders and files to drag around, in the gallery's own folder.
  sandbox = dataDir("gallery") / "Sandbox"
  try:
    createDir(sandbox)
    if not fileExists(sandbox.parentDir / "sample.png"):
      savePng(samplePicture(160, 160, 2), sandbox.parentDir / "sample.png")
    if reset and dirExists(sandbox): removeDir(sandbox)
    if dirExists(sandbox / boxNames[0]): return
    for b in boxNames: createDir(sandbox / b)
    writeFile(sandbox / "Inbox" / "Welcome.md", "# Welcome\n\nDrag this file to the " &
      "**Archive** list, onto a tab, or onto a folder of the path bar.\n\n" &
      "- Hold *Ctrl* to copy instead of moving\n- *Delete* sends it to the trash\n" &
      "- *Undo* puts it back\n")
    writeFile(sandbox / "Inbox" / "Shopping list.txt", "Dates\nCardamom\nCoffee\nSaffron\n")
    writeFile(sandbox / "Inbox" / "Budget 2026.csv", "Month,Amount\nJan,120\nFeb,95\nMar,140\n")
    createDir(sandbox / "Inbox" / "Projects")
    writeFile(sandbox / "Inbox" / "Projects" / "Plan.txt", "1. Sketch\n2. Build\n3. Ship\n")
    writeFile(sandbox / "Archive" / "Old notes.txt", "Written in 2025.\n")
    createDir(sandbox / "Archive" / "2025")
    for i, n in ["Beach", "Sunset", "Garden", "Night"]:
      savePng(samplePicture(320, 220, i), sandbox / "Pictures" / (n & ".png"))
  except OSError, IOError:
    discard

proc refreshFiles() =
  if leftM != nil: leftM.reload()
  if rightM != nil: rightM.reload()
  if trash != nil: trash.reload()

proc startFilesJob(j: FileJob) =
  if j != nil and fJob == nil: fJob = j

proc filesJob() =
  ## The running copy / move / trash: its progress box, then a balloon.
  if fJob != nil and runJobDialog(fJob, jobTitle(fJob.kind)):
    let j = fJob
    fJob = nil
    remember(j)                                   # for Undo
    refreshFiles()
    if j.errors.len > 0: toast(jobSummary(j), glyph = pxWarning, title = "Files")
    elif j.state == jsDone: toast(jobSummary(j), glyph = pxCheck, title = "Files")

proc fileListOf(m: FolderModel; key: string) =
  ## A path bar over a file list; both take dropped files.
  let pb = pathBar(m.dir, key = key)
  if pb.go.len > 0: m.open(pb.go)
  if pb.drop.dropped: startFilesJob(jobFor(pb.drop))
  if pb.error.len > 0: toast(pb.error, glyph = pxWarning, title = "Path")
  let (view, px) = zoomSteps[zoomStep]
  let ev = fileList(m, view, iconSize = px, tapActivates = ui.touch)
  if ev.activated:
    if ev.item.isDir: m.open(ev.item.path)
    else: discard openFile(ev.item.path)
  if ev.zoom != 0: zoomStep = clamp(zoomStep + ev.zoom, 0, zoomSteps.high)
  if ev.drop.dropped: startFilesJob(jobFor(ev.drop))
  if ev.renamed and ev.error.len > 0: toast(ev.error, glyph = pxWarning, title = "Rename")
  if ev.selChanged or m.hot >= 0 or (ui.pressed and mouseIn(ui.lastRect)): focusM = m

proc filesTab() =
  if leftM == nil:
    makeSandbox()
    leftM = newFolderModel(sandbox / boxNames[0])
    rightM = newFolderModel(sandbox / boxNames[1])
    focusM = leftM
    trash = newTrashList()
  if segmented(["Two lists", "This device", "Trash"], filesMode) and filesMode == 2:
    trash.reload()
  case filesMode
  of 0:
    row:
      var seg = min(zoomStep, 2)
      if segmented(["Details", "Tiles", "Icons"], seg): zoomStep = seg
      let some = focusM.selectedPaths.len > 0
      if button(pxTrash & " Delete", enabled = some):
        startFilesJob(newJob(jkTrash, focusM.selectedPaths))
      tooltip "To the trash (Undo brings it back)"
      if button(pxUndo & " Undo", enabled = canUndo()):
        let u = undo()
        refreshFiles()
        if u.error.len > 0: toast(u.error, glyph = pxWarning, title = "Undo")
      if not isCompact(): checkbox("Details pane", sideOn)
      if button("Quick Look", enabled = focusM.items.len > 0): quickOn = true
      tooltip "Space: the file large; Left and Right the one before or after it"
      if button("Properties", enabled = some):
        galleryPropsItems = focusM.selectedItems
        galleryProps = true
      tooltip "Its tags and checksums too"
      if button("Reset"):
        makeSandbox(reset = true)
        leftM.open(sandbox / boxNames[boxSel])
        rightM.open(sandbox / boxNames[1])
    row:
      label "Groups:"
      if combo(["None", "Type", "Date", "Size", "Tag"], galleryGroups, w = dp(110)):
        leftM.setGroups(FileGroups(galleryGroups))
        rightM.setGroups(FileGroups(galleryGroups))
        if galleryGroups > 0: zoomStep = 0
      label "Tag the selection:"
      # (the tags all the selected items have; a click puts one on them all, or takes it off)
      let sel = focusM.selectedItems
      var now: set[FileTag] = if sel.len > 0: {ftRed .. ftGray} else: {}
      for f in sel: now = now * f.tags
      galleryTags = now
      if tagPicker(galleryTags, "gallery-tags", enabled = sel.len > 0):
        for t in FileTag:
          if (t in galleryTags) != (t in now):
            focusM.tagItems(focusM.selectedPaths, t, t in galleryTags)
    paragraph(if ui.touch: "Hold a file until its menu opens, then drag it to the " &
                           "other list, a tab or a folder of the path."
              else: "Drag files between the lists, onto a tab or a folder of the path " &
                    "(Ctrl copies). Ctrl + wheel sizes the icons; resting the mouse on a " &
                    "file shows it in the details pane.", color = ui.theme.gray)
    let tv = tabStrip(boxNames, boxSel, [pxInbox, pxArchive, pxPictures],
                      closable = false, addButton = false, dropKind = "files")
    if tv.selected: leftM.open(sandbox / boxNames[boxSel])
    if tv.dropOn >= 0:
      startFilesJob(jobFor(FileDrop(paths: ui.drag.items, into: sandbox / boxNames[tv.dropOn],
                                    copy: dragCopies())))
    sidePane(sideOn and not isCompact(), sideW, sideH):
      if isCompact():
        fileListOf(leftM, "gallery-left")
      else:
        if listsAt <= 0: listsAt = available() div 2
        split(listsAt, -1):
          col:
            fileListOf(leftM, "gallery-left")
        do:
          col:
            fileListOf(rightM, "gallery-right")
    do:
      discard filePreview(focusM, buttons = false)
  of 1:
    if isCompact():
      let f = placesView([sandbox], key = "gallery")
      if f.len > 0:
        leftM.open(f)
        filesMode = 0
    else:
      if placesAt <= 0: placesAt = dp(220)
      split(placesAt, -1):
        # (room inside its frame; a right click or a long press: its menu)
        let ev = folderTree(placesSel, [sandbox], padding = dp(4))
        # (a right click picks the folder for its menu: the lists wait)
        if ev.picked and dirExists(placesSel) and not ui.rpressed and not longPressed():
          leftM.open(placesSel)
          filesMode = 0
        if ev.drop.dropped: startFilesJob(jobFor(ev.drop))
        contextMenu:
          let isDir = dirExists(placesSel)
          if menuItem("&Open in the Left List", enabled = isDir):
            leftM.open(placesSel)
            filesMode = 0
          if menuItem("Open in the &Right List", enabled = isDir):
            rightM.open(placesSel)
            filesMode = 0
          menuSeparator()
          if menuItem("&Copy as Path", enabled = placesSel.len > 0):
            putClipboardText(placesSel)
            toast("Copied " & placesSel, glyph = pxCopy)
      do:
        let f = placesView([sandbox], key = "gallery")
        if f.len > 0:
          leftM.open(f)
          filesMode = 0
  else:
    paragraph("The system's trash: what Delete sends there. Restore items, or " &
              "delete them for good.", color = ui.theme.gray)
    let te = trashList(trash)
    if te.changed: refreshFiles()
    if te.error.len > 0: toast(te.error, glyph = pxWarning, title = "Trash")


# ---- the Charts page ----------------------------------------------------------------------------

const chMonths = ["Jan", "Feb", "Mar", "Apr", "May", "Jun"]
var chKind = 0
var chEvent = "Hover or click a chart."

# ---- the Records page: business data controls ---------------------------------------------------

var
  ordCols = @[column("Order", 150), column("Date", 80), numberColumn("Amount", 80),
                colorColumn("DA", 30), colorColumn("PD", 30), colorColumn("MA", 30),
                checkColumn("S", 30),
                choiceColumn("Store", ["Engineering", "Kitchen", "Cafeteria", "Banquet"], 110),
                progressColumn("Paid", 80), buttonColumn("", 60)]
  ordRows = @[
    @["Pool area glass door", "01/10/2026", "70.000", "green", "green", "orange", "1", "Engineering", "1", "Open"],
    @["Stewarding general", "13/10/2026", "51.800", "green", "blue", "orange", "0", "Kitchen", "0.25", "Open"],
    @["Order for a la carte", "19/10/2026", "173.800", "green", "green", "orange", "0", "Kitchen", "0.5", "Open"],
    @["Replacement for dishes", "18/10/2026", "65.400", "green", "green", "orange", "0", "Engineering", "0", "Open"],
    @["Roof pump room", "18/10/2026", "870.609", "green", "green", "red", "0", "Engineering", "0.1", "Open"],
    @["Eggs for breakfast", "22/10/2026", "33.920", "green", "blue", "orange", "1", "Kitchen", "1", "Open"],
    @["Bread for canteen", "24/10/2026", "54.155", "green", "green", "orange", "0", "Cafeteria", "0.75", "Open"],
    @["All day dining food", "22/10/2026", "13.360", "green", "green", "orange", "0", "Banquet", "0", "Open"]]
  ordSel = 0
  ordPos = 0
  ordDirty = false
  phone = "968"
  fromDay = date(2026, 10, 1)
  toDay = date(2026, 10, 31)
  accounts = @["Cash", "Bank", "Sales", "Purchases", "Rent", "Salaries", "Utilities"]
  chosenAccounts: seq[string]
  props = @[textProp("Name", "Main store", "General", "What the store is called"),
            boolProp("Active", true, "General", "Inactive stores take no orders"),
            choiceProp("Region", ["North", "South", "East", "West"], 1, "General"),
            numberProp("Budget", 15000.5, 2, "Money", "The yearly budget in OMR"),
            intProp("Staff", 12, "Money"),
            colorProp("Label color", color(0, 128, 0), "Look", "Its color on the map"),
            dateProp("Opened", date(2019, 3, 1), "Look"),
            infoProp("Code", "ST-0042", "Look", "Given by the system")]
  propSel = 0
  accCols = @[column("Account", 200), numberColumn("Debit", 100), numberColumn("Credit", 100)]
  accRows = @[
    TreeRow(level: 0, cells: @["Assets", "25,400.00", ""], open: true, glyph: pxFolder),
    TreeRow(level: 1, cells: @["Cash", "5,400.00", ""], glyph: pxSheet),
    TreeRow(level: 1, cells: @["Bank", "20,000.00", ""], open: true, glyph: pxFolder),
    TreeRow(level: 2, cells: @["Current account", "14,000.00", ""], glyph: pxSheet),
    TreeRow(level: 2, cells: @["Savings", "6,000.00", ""], glyph: pxSheet),
    TreeRow(level: 0, cells: @["Liabilities", "", "8,200.00"], open: true, glyph: pxFolder),
    TreeRow(level: 1, cells: @["Suppliers", "", "3,200.00"], glyph: pxSheet),
    TreeRow(level: 1, cells: @["Loans", "", "5,000.00"], glyph: pxSheet)]
  accSel = 1
  recTab = 0
  wizardOpen = false
  wizardStep = 0
  company = ""

proc ordTotal(): string =
  var t = 0.0
  for o in ordRows:
    var v: float
    if parseNumber(o[2], v): t += v
  formatNumber(t, 3)

proc recordsTab() =
  tabs recTab, ["Data &grid", "Fo&rms", "&Properties", "&Accounts"]:
    case recTab
    of 0:
      let e = grid(ordCols, ordRows.len, proc (r, c: int): string = ordRows[r][c], ordSel,
                   height = 8, rowHeaders = true,
                   style = proc (r, c: int): CellStyle =
                     var v: float
                     if c == 2 and parseNumber(ordRows[r][2], v) and v > 500:
                       cellStyle(fg = color(200, 0, 0), bold = true)
                     else: CellStyle(),
                   footer = proc (c: int): string =
                     if c == 0: $ordRows.len & " orders" elif c == 2: ordTotal() else: "")
      if e.edited: ordRows[e.row][e.col] = e.text
      if e.clicked: toast("Opened " & ordRows[e.row][0], glyph = pxOpen)
      ordPos = ordSel
      case recordNav(ordPos, ordRows.len, ordDirty)
      of raNone: discard
      of raNew:
        ordRows.add @["New order", $today(), "0.000", "green", "green", "orange", "0",
                     "Kitchen", "0", "Open"]
        ordSel = ordRows.high
      of raDelete:
        if ordRows.len > 0:
          ordRows.delete(ordSel)
          ordSel = clamp(ordSel, 0, max(0, ordRows.high))
      else: ordSel = ordPos
      label("Cells hold check boxes, status colors, drop-downs, progress and buttons; " &
            "click the S boxes, F4 on Store, the Open buttons.", color = ui.theme.gray)
    of 1:
      form 0:
        field "&Phone:": maskedEdit(phone, "+### #### ####")
        field "&Period:": dateRange(fromDay, toDay)
        field "Accounts:": dualList(accounts, chosenAccounts, rows = 5)
      row:
        if button("&New company...", w = dp(140)):
          wizardOpen = true
          wizardStep = 0
    of 2:
      let changed = propertyGrid(props, propSel, height = dp(300))
      if changed >= 0: status = props[changed].name & " is " & valueText(props[changed])
    else:
      discard treeGrid(accCols, accRows, accSel, height = 10)
  let act = wizard(wizardOpen, "New company", wizardStep, ["Name", "Address", "Bank", "Done"], 520):
    case wizardStep
    of 0:
      label "&Company name:"
      edit company
      stepDone(company.len > 0)
    of 1:
      label "&Street:"
      edit name
    of 2: label "The bank account comes later."
    else: label("Ready to make " & company & ".")
  if act == waFinish: toast("Made " & company, glyph = pxCheck)

# ---- the Windows page: windows in the window, find, shortcuts ----------------------------------

var
  # (a size grip on each; Notes kept on top -- its pin, its control menu, the
  # Window menu)
  win1 = MdiWindow(title: "Accounts", r: rect(10, 10, 260, 170), open: true, glyph: pxSheet, grip: true)
  win2 = MdiWindow(title: "Invoices", r: rect(150, 70, 260, 170), open: true, glyph: pxDocument, grip: true)
  win3 = MdiWindow(title: "Notes", r: rect(300, 30, 240, 150), open: true, glyph: pxText, grip: true,
                   gripSize: 18, pinned: true)
  winDock = block:
    # docked panels down the right: tabs, groups, a column of icons; the bar
    # at their left edge sizes them
    var dk = newDock()
    discard dk.addColumn()
    discard dk.addGroup(0, [dockPanel("props", "Properties", nfSliders), dockPanel("info", "Info", nfInfo)],
                        share = 45)
    discard dk.addGroup(0, [dockPanel("layers", "Layers", nfImageMultiple)], share = 55)
    discard dk.addColumn(iconic = true)
    discard dk.addGroup(1, [dockPanel("history", "History", nfHistory), dockPanel("swatches", "Swatches", nfPalette)])
    dk
  dockOpacity = 80
  dockVisible = [true, true, false]
  dockSel = 0
  findText = "The quick brown fox jumps over the lazy dog. The dog sleeps."
  finder = FindState(open: true)
  foundAt = -1
  saveKey = "Ctrl+Shift+S"
  aboutGallery = false

proc windowsTab() =
  row:
    if button("Ca&scade", w = dp(90)): mdiCascade("gallery")
    if button("&Tile", w = dp(90)): mdiTile("gallery")
    if button("&Open all", w = dp(90)):
      win1.open = true
      win2.open = true
      win3.open = true
    if not isCompact():
      spring()
      label "Save shortcut:"
      hotkeyEdit(saveKey)
  if isCompact():                       # (a phone: on a line of its own)
    row:
      label "Save shortcut:"
      hotkeyEdit(saveKey)
  if hotkeyPressed(saveKey): toast("Saved (" & saveKey & ")", glyph = pxSave)
  if not finder.open:
    if button("Fin&d...") or hotkeyPressed("Ctrl+F"): finder.open = true
  let fe = findBar(finder)
  if fe.next or fe.prev:
    let start = if foundAt < 0: 0 elif fe.next: foundAt + 1 else: foundAt
    foundAt = findIn(findText, finder.what, start, finder.matchCase, finder.wholeWord,
                     backwards = fe.prev)
    status = if foundAt < 0: "Not found" else: "Found at " & $foundAt
  mdiArea(-1, "gallery"):
    mdiWindow(win1):
      factList({"Cash": "5,400.00", "Bank": "20,000.00", "Total": "25,400.00"})
    mdiWindow(win2):
      for i in 1 .. 12: label "Invoice " & $(40 + i)
    mdiWindow(win3):
      paragraph(findText)
    if not isCompact():
      discard dockPanels(winDock, "gallery", proc (key: string) =
        case key
        of "props":
          label "Opacity:"
          slider(dockOpacity, 0, 100)
          label($dockOpacity & " %", color = ui.theme.gray)
        of "info":
          factList({"Windows": "3", "Kept on top": (if win3.pinned: "Notes" else: "none")})
        of "layers":
          for i, n in ["Text", "Shapes", "Background"]:
            checkbox(n, dockVisible[i])
        of "history":
          for s in ["Open", "Move", "Size", "Pin"]: label s
        of "swatches":
          label "Color:"
          colorWell(wellColor, "dockwell", dp(60))
        else: discard)


# ---- the Planning page --------------------------------------------------------------------------

let pToday = today()
var pLanes = @[
  KanbanLane(title: "To do", cards: @[
    KanbanCard(title: "Price list", detail: "For the new menu", tag: color(219, 68, 55),
               who: "Sultan Al-Said", due: pToday.addDays(3)),
    KanbanCard(title: "Staff rota", due: pToday.addDays(-2), who: "Amal Z")]),
  KanbanLane(title: "Doing", limit: 2, cards: @[
    KanbanCard(title: "Pool repair", detail: "Pump and filter", tag: color(66, 133, 244))]),
  KanbanLane(title: "Done", cards: @[KanbanCard(title: "Fire drill")])]
var pKsel: KanbanPos = (0, 0)
var pTasks = @[
  GanttTask(name: "Opening", start: pToday.addDays(-2), finish: pToday.addDays(20)),
  GanttTask(name: "Kitchen", start: pToday.addDays(-2), finish: pToday.addDays(6), progress: 0.7,
            level: 1, color: color(219, 68, 55)),
  GanttTask(name: "Rooms", start: pToday.addDays(3), finish: pToday.addDays(12), progress: 0.3,
            level: 1, deps: @[1]),
  GanttTask(name: "Soft opening", start: pToday.addDays(18), finish: pToday.addDays(18),
            level: 1, milestone: true, deps: @[2])]
var pGsel = 1
var pScale = gsDay
var pItems = @[
  Appointment(title: "Audit", day: pToday, start: 9 * 60, finish: 11 * 60),
  Appointment(title: "Holiday", day: pToday.addDays(2), allDay: true, color: color(15, 157, 88)),
  Appointment(title: "Review", day: pToday.addDays(1), start: 14 * 60, finish: 15 * 60 + 30)]
var pDay = pToday
var pMode = amMonth
var pOrg = @[
  OrgNode(name: "Amal Al-Harthy", title: "General manager", parent: -1),
  OrgNode(name: "Badr Al-Kindi", title: "Rooms", parent: 0, color: color(66, 133, 244)),
  OrgNode(name: "Dana Al-Said", title: "Food & beverage", parent: 0, color: color(219, 68, 55)),
  OrgNode(name: "Eid Saleh", title: "Front office", parent: 1),
  OrgNode(name: "Huda Nasser", title: "Restaurant", parent: 2)]
var pOsel = 0
var pTab = 0

proc planningTab() =
  kpiRow:
    discard kpiTile("Revenue", "OMR 84,120", 0.125, "vs last month",
                    trend = [3.0, 4, 3.5, 5, 6, 5.5, 7], target = 0.68)
    discard kpiTile("Complaints", "12", -0.2, "vs last month", lowerIsBetter = true,
                    color = color(219, 68, 55))
    discard statCard(pxUser, "Guests", "214", "38 arriving today", color(15, 157, 88))
  tabs pTab, ["&Board", "&Gantt", "&Agenda", "&People"]:
    case pTab
    of 0:
      let e = kanbanBoard(pLanes, pKsel)
      if e.added: pLanes[e.lane].cards.add KanbanCard(title: "New card")
      if e.moved: toast("Moved to " & pLanes[e.toPos.lane].title)
    of 1: discard ganttView(pTasks, pGsel, pScale)
    of 2:
      let e = agendaView(pItems, pDay, pMode)
      if e.added: pItems.add Appointment(title: "New", day: e.addDay, allDay: e.addMinute < 0,
                                         start: max(0, e.addMinute), finish: max(0, e.addMinute) + 60)
    else: discard orgChart(pOrg, pOsel)

# ---- the Map and 3D page ------------------------------------------------------------------------

var mapState = MapState()
var mapPicked = "Click a country"
var sales3d = bars3d(@[@[12.0, 18, 9, 22], @[8.0, 14, 16, 11], @[5.0, 7, 12, 15]],
                     ["North", "South", "East"], ["Q1", "Q2", "Q3", "Q4"], showValues = true)
var sales3dCam = camera3(yaw = 30, pitch = 28)
fitView(sales3d, sales3dCam)
var model3d = Scene3()
block:
  var b = box(1.2, 0.6, 0.8, color(0, 0, 160), name = "Base")
  b.edges = true
  discard model3d.add b
  var sp = sphere(0.45, color(200, 0, 0), name = "Ball")
  sp.pos = vec3(0, 0.75, 0)
  discard model3d.add sp
  var c = cone(0.3, 0.6, color(0, 140, 0), name = "Cone")
  c.pos = vec3(0.9, 0, 0.3)
  discard model3d.add c
  model3d.addGrid(4, 8, -0.3)
  model3d.addAxes(1.5)
var model3dCam = camera3()
fitView(model3d, model3dCam)
addShadow(model3d)
var model3dPick = "nothing yet"
var show3d = 0

proc carModel(): Scene3 =
  ## A car made in code, its parts named as a model from Blender has them:
  ## the body, four wheels, a door; two clips (the door, the wheels).
  result.materials.add Material3(name: "CarPaint", baseColor: [0.7'f32, 0.05, 0.08, 1], metallic: 0.6,
                                 roughness: 0.3, alphaCutoff: 0.5)
  result.materials.add Material3(name: "Tire", baseColor: [0.08'f32, 0.08, 0.08, 1], metallic: 0,
                                 roughness: 0.9, alphaCutoff: 0.5)
  let car = result.addNode(newNode("Car"))
  proc part(s: var Scene3; m: Mesh3; parent: int; name: string; at = vec3(0, 0, 0);
            turn = Quat(w: 1)): int =
    var n = newNode(name, parent)
    n.t = at
    n.r = turn
    result = s.addNode(n)
    var mm = m
    mm.node = result
    s.nodes[result].meshes.add s.meshes.len
    s.meshes.add mm
  var body = box(4, 1, 2, name = "Body")
  body.material = 0
  discard result.part(body, car, "Body")
  for (name, x, z) in [("Wheel_FL", 1.3, 1.0), ("Wheel_FR", 1.3, -1.0), ("Wheel_RL", -1.3, 1.0),
                       ("Wheel_RR", -1.3, -1.0)]:
    var w = cylinder(0.45, 0.3, name = name)
    w.material = 1
    discard result.part(w, car, name, vec3(x, -0.5, z), quatAxis(vec3(1, 0, 0), 90))
  var door = box(1.2, 0.8, 0.05, name = "Door")
  for v in door.verts.mitems: v = Vec3(x: v.x - 0.6, y: v.y, z: v.z)   # (its hinge at the front)
  door.material = 0
  let di = result.part(door, car, "Door", vec3(0.6, 0, 1.02))
  result.animations.add Animation3(name: "DoorOpen", duration: 1, channels: @[
    AnimChannel3(node: di, path: apRotation, times: @[0'f32, 1],
                 values: @[0'f32, 0, 0, 1, 0, sin(PI / 4).float32, 0, cos(PI / 4).float32])])
  var spin = Animation3(name: "WheelsTurn", duration: 2)
  for name in ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]:
    var vals: seq[float32]
    for k in 0 .. 4:
      let q = quatAxis(vec3(0, 0, 1), -90.0 * k.float) * quatAxis(vec3(1, 0, 0), 90)
      vals.add [q.x, q.y, q.z, q.w]
    spin.channels.add AnimChannel3(node: result.findNode(name), path: apRotation,
                                   times: @[0'f32, 0.5, 1, 1.5, 2], values: vals)
  result.animations.add spin
  sceneChanged(result)

var car3d = carModel()
var car3dCam = camera3(yaw = 35, pitch = 18)
fitView(car3d, car3dCam)
addShadow(car3d)              # (a soft shadow on the ground under it)
var doorOpen = false
var carPick = "Click a part"

var streets = false         # the street map (OpenStreetMap's tiles: the network)
var streetMap = TileMapState(lat: 23.588, lon: 58.3829, zoom: 12)

proc mapTab() =
  # (big screens: down to the bottom)
  let tall = not isCompact()
  adaptive(360):
    col:
      if streets:
        discard tileMap(streetMap, osmTiles(), height = if tall: max(dp(300), remainingH() - CtrlH - Gap)
                                                         else: dp(300),
                        markers = [MapMarker(lat: 23.588, lon: 58.3829, label: "Muscat")], key = "gallery")
        row:
          label "OpenStreetMap's tiles, from the network"
          spring()
          if button("Wo&rld map"): streets = false
      else:
        let ev = mapView(mapState, height = if tall: max(dp(300), remainingH() - CtrlH - Gap)
                                            else: dp(300),
                         values = [("OM", 120.0), ("AE", 340.0), ("SA", 510.0), ("IN", 800.0),
                                   ("GB", 380.0), ("US", 950.0), ("QA", 150.0)],
                         markers = [cityMarker("Muscat", size = 6), cityMarker("Mumbai"),
                                    cityMarker("London"), cityMarker("New York")],
                         routes = [MapRoute(fromLat: 23.59, fromLon: 58.41, toLat: 51.51, toLon: -0.13)],
                         legendTitle = "Sales (OMR k)", key = "gallery")
        if ev.clicked and ev.country >= 0: mapPicked = ev.name & " (" & ev.code & ")"
        row:
          label mapPicked
          spring()
          if button("G&ulf"): mapState.fitTo(["OM", "AE", "SA", "QA", "BH", "KW"])
          if button("Wo&rld"): mapState.resetView()
          if button("Stree&ts"): streets = true
    col:
      segmented(["Bars", "Model", "Car"], show3d)
      let h3 = if tall: max(dp(270), remainingH() - 2 * (FontH + Gap)) else: dp(270)
      if show3d == 0:
        discard view3d(sales3d, sales3dCam, height = h3, key = "bars")
      elif show3d == 2:
        # (its clips move on with the frames: a model's parts by name)
        if car3d.animate(1 / 60): wakeIn(16)
        let ev = view3d(car3d, car3dCam, height = h3 - CtrlH - Gap, key = "car")
        if ev.clicked: carPick = if ev.nodeName.len > 0: ev.nodeName else: "nothing"
        row:
          if button(if doorOpen: "Close the &door" else: "Open the &door"):
            doorOpen = not doorOpen
            car3d.play("DoorOpen", loop = false, speed = if doorOpen: 1.0 else: -1.0)
          if button("&Wheels"):
            if car3d.isPlaying("WheelsTurn"): car3d.stop("WheelsTurn") else: car3d.play("WheelsTurn")
          if button("&Paint"):
            car3d.recolor("CarPaint", if car3d.materials[0].baseColor[2] > 0.5: color(180, 12, 20)
                                      else: color(20, 60, 170))
          label carPick
      else:
        let ev = view3d(model3d, model3dCam, height = h3, key = "model")
        if ev.clicked:
          model3dPick = if ev.picked >= 0: model3d.meshes[ev.picked].name else: "nothing"
        label "Clicked: " & model3dPick
      label("Drag to turn, Shift+drag to move, the wheel or + / - to zoom.",
            color = ui.theme.gray)

# ---- the HTML page ---------------------------------------------------------------------------------

var webUrl = "html:<h2>Web view</h2><p>With the system's engine this is the system's own " &
             "<b>browser</b> (the phone's on Android); with the kit's, local pages are read by " &
             "the kit.</p><p><button onclick=\"retro.post('Hello from the page')\">Say hello" &
             "</button></p><p><a href=\"https://nim-lang.org\">nim-lang.org</a></p>"
var webSystem = false       # the system's engine on the desktop too
var webSaid = ""            # what the page's script posted last
const reportHtml = "<h3>Sales <u>report</u></h3><p>Up <b>12%</b>, costs " &
  "<span style=\"color:#c00\">down</span>, <mark>new store</mark> open.</p>" &
  "<table><tr><th>Month</th><th align=right>Sales</th></tr>" &
  "<tr><td>August</td><td align=right>1,020</td></tr>" &
  "<tr><td>September</td><td align=right>980</td></tr></table>" &
  "<ul><li>North<li>South</ul><script>alert(1)</script>"

proc htmlTab() =
  adaptive(420):
    col:
      label "An HTML page read by the kit (no scripts run):", bold = true
      # (down to the bottom on a big screen)
      let h = htmlView(reportHtml, key = "gallery",
                       height = if isCompact(): 260 else: max(260, remainingH()))
      if h.link.len > 0: discard openLink(h.link)
    col:
      label "A web view:", bold = true
      let w = webView(webUrl, key = "gallery", height = if isCompact(): 220
                      else: max(220, remainingH() - 2 * (CtrlH + Gap)),
                      engine = if webSystem: weSystem else: weAuto)
      for m in w.messages: webSaid = "The page said: " & m
      row:
        if button("&Back", enabled = w.canGoBack): discard webGoBack("gallery")
        if button("nim-lang.org"): webUrl = "https://nim-lang.org"
        checkbox("System engine", webSystem)
      label(if webSaid.len > 0: webSaid else: w.title)


# ---- the Canvas page: the HTML5 Canvas 2D API ------------------------------------------------------

var
  starAngle = 0.0
  inkSel = 0
  padReady = false
  padClear = false

proc starPath(ctx: Canvas2D; outer, inner: float) =
  ctx.beginPath()
  for i in 0 .. 9:
    let r = if i mod 2 == 0: outer else: inner
    let a = float(i) * PI / 5 - PI / 2
    if i == 0: ctx.moveTo(r * cos(a), r * sin(a))
    else: ctx.lineTo(r * cos(a), r * sin(a))
  ctx.closePath()

proc canvasTab() =
  adaptive(420):
    col:
      label "The HTML5 Canvas API: gradients, curves, shadows, text. Drag the star to turn it.",
            bold = true
      let tall = not isCompact()               # (big screens: down to the bottom)
      canvas2d(ctx, 0, if tall: max(300, remainingH()) else: 300):
        let w = ctx.width
        let h = ctx.height
        let sky = ctx.createLinearGradient(0, 0, 0, h)
        sky.addColorStop(0, "#000080")
        sky.addColorStop(1, "#1084d0")
        ctx.fillStyle = sky
        ctx.fillRect(0, 0, w, h)
        let sun = ctx.createRadialGradient(w * 0.8, h * 0.25, 4, w * 0.8, h * 0.25, 70)
        sun.addColorStop(0, "#fff7a0")
        sun.addColorStop(1, "rgba(255, 200, 0, 0)")
        ctx.fillStyle = sun
        ctx.fillRect(0, 0, w, h)
        ctx.fillStyle = "#2e7d32"
        ctx.beginPath()
        ctx.moveTo(0, h)
        ctx.bezierCurveTo(w * 0.3, h * 0.45, w * 0.6, h * 0.95, w, h * 0.6)
        ctx.lineTo(w, h)
        ctx.closePath()
        ctx.fill()
        ctx.save()
        ctx.translate(w * 0.3, h * 0.4)
        ctx.rotate(starAngle)
        ctx.shadowColor = "rgba(0, 0, 0, 0.5)"
        ctx.shadowBlur = 8
        ctx.shadowOffsetX = 4
        ctx.shadowOffsetY = 4
        starPath(ctx, 60, 26)
        let hot = ctx.isPointInPath(ctx.input.x, ctx.input.y)   # under the pointer
        ctx.fillStyle = if hot: "gold" else: "#f5d76e"
        ctx.fill()
        ctx.lineWidth = 2
        ctx.strokeStyle = "#8a6d00"
        ctx.stroke()
        ctx.restore()
        ctx.font = "bold 20px sans-serif"
        ctx.fillStyle = "white"
        ctx.fillText("Retro canvas", 16, 32)
        ctx.setLineDash([6, 4])
        ctx.strokeStyle = "rgba(255, 255, 255, 0.7)"
        ctx.strokeRect(8, 8, w - 16, h - 16)
        if ctx.input.dragging: starAngle += ctx.input.dx / 80
    col:
      label "A sketch pad (a retained canvas): draw with the mouse or a finger.", bold = true
      let padH = if isCompact(): 300 else: max(300, remainingH() - CtrlH - Gap)
      canvas2dWith(pad, 0, padH, CanvasOptions(retained: true, key: "pad")):
        if not padReady or padClear:
          pad.reset()
          pad.fillStyle = "white"
          pad.fillRect(0, 0, pad.width, pad.height)
          pad.strokeStyle = "#808080"          # the edge of the paper
          pad.lineWidth = 1
          pad.strokeRect(0.5, 0.5, pad.width - 1, pad.height - 1)
          padReady = true
          padClear = false
        let i = pad.input
        if i.down and (i.dx != 0 or i.dy != 0):
          pad.strokeStyle = ["#000080", "#c00000", "#008000"][inkSel]
          pad.lineWidth = 3
          pad.lineCap = "round"
          pad.beginPath()
          pad.moveTo(i.x - i.dx, i.y - i.dy)
          pad.lineTo(i.x, i.y)
          pad.stroke()
      row:
        segmented(["Blue", "Red", "Green"], inkSel)
        if button("C&lear"): padClear = true

# ---- the Reports page: an HTML template, a preview, PDF and printing ---------------------------------

const quoteTemplate = """
<header><span>Gulf Print House</span><span>Quote {{number}}</span></header>
<footer><span>{{date}}</span><span>Page {page} of {pages}</span></footer>
<table class="plain"><tr>
  <td width="60%"><h1>Gulf Print House</h1>Way 3021, Muscat<br>Tel. +968 2400 0000</td>
  <td align="right"><h2>QUOTE</h2>No. <b>{{number}}</b><br>Date: {{date}}</td>
</tr></table>
<p>For <b>{{customer}}</b>:</p>
<table>
<thead><tr><th width="55%">Item</th><th align="right">Qty</th><th align="right">Price</th>
<th align="right">Amount</th></tr></thead>
<tbody>{{#lines}}<tr><td>{{name}}</td><td>{{qty|n0}}</td><td>{{price|n3}}</td>
<td>{{amount|n3}}</td></tr>{{/lines}}</tbody>
<tfoot><tr><td colspan="3" align="right">Total (OMR)</td><td>{{total|n3}}</td></tr></tfoot>
</table>
<p style="text-align: right"><small>Valid for 30 days.</small></p>
<p dir="rtl">شكراً لتعاملكم معنا.</p>
"""

const quoteItems = ["Business cards, 500", "Letterheads, 1,000", "Envelopes DL, 500",
                    "Roll-up banner", "Brochures A4, 250", "Stickers, 1,000",
                    "Calendars 2027, 100", "Menu cards, 50"]
var
  quoteCustomer = "Al Noor Trading"
  quoteLines = 6
  quoteDoc: Report
  quoteMadeFor = ""
  quoteStatus = "Change the customer or the lines: the document follows."
  quoteSaving = false                      # (the Save As dialog is open)
  quotePath = ""

proc quoteData(): JsonNode =
  var items = newJArray()
  var total = 0.0
  for i in 0 ..< quoteLines:
    let qty = float(1 + (i * 7) mod 5)
    let price = 12.5 + float((i * 13) mod 40)
    total += qty * price
    items.add %*{"name": quoteItems[i mod quoteItems.len], "qty": qty, "price": price,
                 "amount": qty * price}
  %*{"number": "Q-2026-118", "date": $today(), "customer": quoteCustomer,
     "lines": items, "total": total}

proc reportsTab() =
  let data = quoteData()
  if $data != quoteMadeFor:                 # made again only when the data changed
    quoteMadeFor = $data
    quoteDoc = reportFromHtml(renderTemplate(quoteTemplate, data))
  proc quoteForm() =
    group "&Quote":
      form 70:
        field "Customer:": edit quoteCustomer
        field "&Lines:": intEdit(quoteLines, lo = 0, hi = 400)
      label "From an HTML template filled with data (Mustache style), laid out on A4 " &
            "pages: headers and footers, the table's header again on each page, totals.",
            color = ui.theme.gray
    row:
      if button(pxPdf & " Save &PDF..."):
        quoteSaving = true
        quotePath = "quote.pdf"
      if button(pxPrint & " P&rint"): quoteStatus = quoteDoc.printReport().message
    # (Save As: the system's dialog; in a web page, the browser's -- the file
    # written in /downloads goes to the user)
    if filePicker(quoteSaving, quotePath, fmSave, ["*.pdf"], title = "Save the Quote"):
      try:
        quoteDoc.savePdf(quotePath)
        quoteStatus = "Saved " & quotePath
      except IOError, OSError:
        quoteStatus = "Could not save " & quotePath
    label quoteStatus
  if isCompact():                           # a phone: the form, then the pages
    quoteForm()
    let ev = reportView(quoteDoc, height = max(dp(320), remainingH()), key = "gallery")
    if ev.link.len > 0: discard openLink(ev.link)
  else:
    row([230, -1]):
      col: quoteForm()
      col:
        let ev = reportView(quoteDoc, key = "gallery")
        if ev.link.len > 0: discard openLink(ev.link)

# ---- the System page: the system's own features (retroui/system) -------------------------------------

var
  sysAnswer = ""
  sysScreenOn = false
  sysAskPlace = false
  sysLogin = false
  sysLoginRead = false
  sysWords = "Hello from Retro Nim UI"
  sysDevice: DeviceInfo
  sysDeviceAt = -10.0
  sysCamera = false
  sysTorch = false
  sysSecret = ""
  clipPath = ""
let tune = joinSounds([makeTone(523, 140), makeTone(659, 140), makeTone(784, 260)])
const patternGif = staticRead("assets/pattern.gif")
let gifFrames = loadGif(patternGif)
const clipMp4 = staticRead("assets/clip.mp4")      # (6 s, 320 x 180, a tone: made with ffmpeg)
const clipWebm = staticRead("assets/clip.webm")

proc clipFile(): string =
  ## The Gallery's clip, written once where the player can read it: MP4
  ## (H.264), or WebM (VP9) for a browser without H.264.
  if clipPath.len == 0:
    let webm = when defined(wasm): systemCall("canplay", "video/mp4; codecs=\"avc1.42E01E\"") != "1"
               else: false
    clipPath = getTempDir() / (if webm: "retro-gallery-clip.webm" else: "retro-gallery-clip.mp4")
    try: writeFile(clipPath, if webm: clipWebm else: clipMp4)
    except IOError, OSError: discard
  clipPath

proc placeText(p: Place): string =
  case p.state
  of psOk: formatFloat(p.lat, ffDecimal, 5) & ", " & formatFloat(p.lon, ffDecimal, 5) &
           " (within " & $int(p.accuracy) & " m)"
  of psWaiting: "Looking..."
  of psDenied: "The place was not allowed."
  of psNone: "No place on this device."

var
  hwAt = -100.0                         # (the System tab's hardware, looked at once a second)
  hwLight, hwBright = -1.0
  hwSensing = false
  hwPhotos: seq[PhotoItem]
  hwThumbs: seq[Bitmap]

proc systemTab() =
  if epochTime() - sysDeviceAt > 2:          # (asked again every 2 seconds, not every frame)
    sysDevice = deviceInfo()
    sysDeviceAt = epochTime()
  if not sysLoginRead:
    sysLoginRead = true
    sysLogin = openAtLogin("Retro Gallery")
  let d = sysDevice
  row([300, -1]):
    col:
      card("The device"):
        factList({"Device": d.name, "System": d.system, "Language": d.language,
                  "Battery": (if d.battery.level < 0: "unknown"
                              else: $d.battery.level & "%" & (if d.battery.charging: ", charging" else: "")),
                  "Look": (if d.dark: "dark" else: "light"),
                  "Network": (if d.online: "connected" else: "offline"),
                  "Processors": $d.cpus})
      card("Native code"):
        when defined(android):
          if button("Build.MODEL (Java)"): sysAnswer = javaStatic("android.os.Build", "MODEL")
        elif defined(macosx) or defined(ios):
          if button("Host name (Objective-C)"):
            sysAnswer = toNim(objcSend(ObjcId, objcSend(ObjcId, objcClass("NSProcessInfo"), "processInfo"), "hostName"))
        elif defined(windows):
          if button("Documents (Win32)"): sysAnswer = windowsDocumentsFolder()
        elif defined(wasm):
          if button("Installed? (the page)"):
            sysAnswer = if systemCall("installed", "") == "1": "Installed as an app." else: "Open in a browser tab."
        else:
          if button("getpid (libc)"):
            let libc = nativeLib("libc.so.6", "libc.so", "libc.so.7")
            let getpid = nativeProc[proc (): cint {.cdecl.}](libc, "getpid")
            sysAnswer = if getpid != nil: "Process " & $getpid() else: "no libc"
    for (tag, action) in notificationActions():   # (its button pressed, on Android)
      if tag == "gallery": sysAnswer = "Pressed \"" & action & "\" in the notification."
    col:
      card("Tell the user"):
        row:
          if button("&Notify"):
            sysAnswer = if notify("Retro Gallery", "A notification of the system.", tag = "gallery",
                                  actions = ["Thanks"]): "Notified."
                        else: "No notifications here: a toast instead."
            if sysAnswer.startsWith("No"): toast("A notification of the system.", title = "Retro Gallery")
          if button("&Badge"):
            setBadge(if badgeCount() > 0: 0 else: 3)
            sysAnswer = "The badge: " & $badgeCount() & "."
          if button("&Attention"):
            sysAnswer = if requestAttention(): "Asked: it shows while the window is behind others."
                        else: "No such sign on this system."
          if button("&Beep"): beepSystem()
        row:
          if button("&Vibrate"): sysAnswer = if vibrate(80): "Buzzed." else: "Nothing buzzes here."
          if button("&Tap felt"): sysAnswer = if haptic(hSuccess): "Felt." else: "Nothing is felt here."
          if toggle("Keep the screen &on", sysScreenOn):
            sysAnswer = if keepScreenOn(sysScreenOn): "The screen stays on: " & $sysScreenOn & "."
                        else: "This system decides."
      card("Share, speak, the place"):
        row:
          if button("S&hare"):
            if share(text = "Retro Nim UI", url = "https://github.com/foxoman/retroui"):
              sysAnswer = "Shared."
            else:
              putClipboardText("https://github.com/foxoman/retroui")
              sysAnswer = "No share sheet here: the link was copied."
          if button("&Where am I?"): sysAskPlace = true
          if toggle("Start with the &computer", sysLogin):
            sysAnswer = if setOpenAtLogin(sysLogin, "Retro Gallery"): (if sysLogin: "Starts with the computer." else: "Does not start with the computer.")
                        else: "This system decides."
        row([-1, 0, 0]):
          edit sysWords
          if button("S&peak"):
            sysAnswer = if speak(sysWords): "Speaking." else: "No voice here."
          if button("Sto&p"): stopSpeaking()
        if sysAskPlace:
          let p = location()
          label "The place: " & placeText(p)
          if p.state == psWaiting: wakeIn(400)
      card("The camera, the microphone, a secret"):
        row:
          if toggle("&Camera", sysCamera): sysAnswer = if sysCamera: "The camera is on while it is shown." else: ""
          if button(if recordingSound(): "Stop &recording" else: "&Record a note"):
            if recordingSound():
              let ms = stopRecordingSound()
              sysAnswer = if ms > 0: "Recorded " & $(ms div 1000) & " s: " & getTempDir() / "gallery-note.wav"
                          else: "The note could not be written."
            elif not recordSound(getTempDir() / "gallery-note.wav"):
              sysAnswer = "No microphone here (or it was not allowed)."
          if recordingSound():
            progress(soundLevel(), w = dp(80))
            wakeIn(100)
        if sysCamera:
          let cam = cameraView(height = dp(150), key = "gallery")
          if cam.error.len > 0: label cam.error, color = ui.theme.gray
          if cam.photo.len > 0: sysAnswer = "The photo: " & cam.photo
          # (a phone's camera: zoom, the torch, a photo at the sensor's size)
          let caps = cameraCaps("gallery")
          row:
            if button("Ph&oto"): cameraPhoto("gallery", getTempDir() / "gallery-photo.jpg")
            if caps.zoomMax > caps.zoomMin:
              if button("Zoom -", enabled = cam.zoom > caps.zoomMin): cameraZoom("gallery", cam.zoom / 1.5)
              if button("Zoom +", enabled = cam.zoom < caps.zoomMax): cameraZoom("gallery", cam.zoom * 1.5)
              label "x" & formatFloat(cam.zoom, ffDecimal, 1)
            if caps.flash and checkbox("Torch", sysTorch):
              cameraFlash("gallery", if sysTorch: cflTorch else: cflOff)
            if caps.photoW > 0: label $caps.photoW & " x " & $caps.photoH, color = ui.theme.gray
        row([-1, 0, 0]):
          edit sysSecret
          if button("&Keep"):
            sysAnswer = if saveSecret("Retro Gallery", "secret", sysSecret): "Kept where only you can read it."
                        else: "It could not be kept."
          if button("&Read"):
            let back = loadSecret("Retro Gallery", "secret")
            sysAnswer = if back.len > 0: "The secret: " & back else: "No secret kept."
      label sysAnswer
  card("Sound and video"):
    row:
      if button("T&one"): discard tone(660, 180)
      if button("T&une"): discard playSound(tune)
      if button("&Error sound"): uiSound(usError)
      if button("No&tify sound"): uiSound(usNotify)
      animation(gifFrames, height = dp(28))
    let ev = videoView(clipFile(), height = dp(200), key = "galleryclip")
    if ev.error.len > 0: label "The clip: " & ev.error, color = ui.theme.gray
  # (0.87: the device's hardware, the desktop's shell, the user's own data -- each part: can it here,
  # ask, then the call)
  if epochTime() - hwAt > 1:
    hwAt = epochTime()
    hwLight = volume()
    hwBright = screenBrightness()
  wakeIn(1000)
  card("The hardware (retroui/hardware)"):
    factList({"Torch": (if canTorch(): (if torch(): "on" else: "off") else: "none here"),
              "NFC": $nfcState(), "Bluetooth": $bluetoothState(),
              "Screen": (if screenLocked(): "locked" elif screenOn(): "on" else: "off"),
              "Saving power": (if powerSaving(): "yes" else: "no"),
              "On its battery": (if onBattery(): "yes" else: "no")})
    if canTorch():
      var t = torch()
      if toggle("&Torch", t): setTorch(t)
    if hwBright >= 0 and canScreenBrightness():
      var b = int(hwBright * 100)
      row:
        label "Brightness:"
        if slider(b, 1, 100, w = dp(160)):
          hwBright = b / 100
          setScreenBrightness(hwBright)
    if hwLight >= 0:
      var v = int(hwLight * 100)
      row:
        label "Volume:"
        if slider(v, 0, 100, w = dp(160), enabled = canVolume()):
          hwLight = v / 100
          setVolume(hwLight)
    if canSensor(skLight):
      if not hwSensing: hwSensing = startSensor(skLight)
      let lux = sensor(skLight)
      label("Light: " & (if lux == lux: $int(lux) & " lux" else: "..."))
  card("The desktop (retroui/shell)"):
    row:
      if button("&Open with the Gallery", enabled = canFileTypes()):
        sysAnswer = if registerFileTypes(["rgal"], "Retro Gallery file"): "Files ending in .rgal open here now."
                    else: "Not here."
      if button("Icon &menu", enabled = canDockMenu()):
        discard setDockMenu(["New Window", "Show the Clock"])
        sysAnswer = "Right-click the Gallery's icon in the dock."
    let pick = dockMenuPicked()
    if pick >= 0: sysAnswer = "From the icon's menu: item " & $(pick + 1)
    for f in openedFiles(): addRecentFile(f)
    let rec = recentFiles()
    label(if rec.len == 0: "No recent files: open one with the Gallery." else: "Recent: " & rec[0].extractFilename,
          color = ui.theme.gray)
  card("Your own data (retroui/personal)"):
    row:
      if canContacts():
        if contactsAllowed() == paAsk:
          if button("&Contacts..."): askContacts()
        elif contactsAllowed() == paYes and button("&Contacts"):
          sysAnswer = $contacts(500).len & " contacts"
      if canCalendar():
        if calendarAllowed() == paAsk:
          if button("&Calendar..."): askCalendar()
        elif calendarAllowed() == paYes and button("This &week"):
          sysAnswer = $calendarEvents(now(), now() + initDuration(days = 7)).len & " events this week"
      if canPhotos():
        if photosAllowed() == paAsk:
          if button("&Photos..."): askPhotos()
        elif photosAllowed() == paYes and button("&Photos"):
          hwPhotos = photos(6)
          hwThumbs.setLen(0)
          for p in hwPhotos: hwThumbs.add photoPicture(p, dp(64))
    if hwThumbs.len > 0:
      row:
        for b in hwThumbs:
          if b != nil: drawBitmap(place(dp(64), dp(64)), b)

var settings: array[40, tuple[on: bool, name: string]]
for i in 0 ..< settings.len:
  settings[i] = (i mod 3 == 0, "Setting number " & $(i + 1))

# ---- Forms & Code: forms and grids from types, undo, the code editor, pages, jobs ---------------

type
  Shift = enum Morning, Evening, Night
  Staff = object
    name {.caption: "Full name", required, maxLen: 40.}: string
    age {.limits: (16, 70).}: int
    shift: Shift
    startDate: Date
    hourly {.decimals: 2.}: float
    remote: bool
    notes {.multiline: 2, help: "Anything the manager should know".}: string

const contacts = [("Maryam Al Balushi", "Designer", "Muscat"), ("Salim Al Harthy", "Engineer", "Sohar"),
                  ("Aisha Al Said", "Manager", "Nizwa"), ("Khalid Al Rawahi", "Driver", "Sur"),
                  ("Noor Al Hinai", "Nurse", "Salalah")]

var
  kTab = 0
  staff = Staff(name: "Maryam Al Balushi", age: 29, shift: Evening,
                startDate: Date(year: 2026, month: 9, day: 1), hourly: 6.5)
  staffList = @[Staff(name: "Salim Al Harthy", age: 41, startDate: Date(year: 2025, month: 2, day: 15),
                      hourly: 7.25),
                Staff(name: "Aisha Al Said", age: 35, shift: Night,
                      startDate: Date(year: 2026, month: 5, day: 3), hourly: 8.0, remote: true)]
  staffSel = 0
  history: UndoStack           # (Edit, Undo: the form's changes and the rows added)
  codeText = "import retroui\n\n# A code editor: colors by language, line numbers, find (F3)\n" &
             "var count = 0\n\napp \"Counter\", 240, 90:\n  row:\n" &
             "    if button(\"&Add\"): inc count   # Ctrl+/ comments a line\n" &
             "    label \"Count: \" & $count\n"
  codeLang = 1
  codeFind = ""
  contactSel = 0
  contactOpen = false
  nav = initPages("contacts")
  primeTo = 3_000_000
  primeJob: Job[int]
  wideBar = false
  trayOn = false
  showCode = false
  springOver = false                   # (the Motion page's)
  motionDoor = false
  travelPick = -1
  noteShown = false
  glideRows = @["Mail", "Files", "Atelier", "Board", "Navigator"]
  changeRows = @["Notepad", "Podcast", "Music", "Tasks"]
  galleryLottie: Lottie
  dropAt = -1
  staggerRound = 0
  ballOn = false
  ball, ballWas: tuple[x, y, vx, vy: float] = (20.0, 10.0, 160.0, 0.0)
  term: Terminal                       # (the Terminal page's shell: started when it is first shown)
  surfBlur = 16                        # (the Surfaces page's)
  surfShadow = 8
  surfCorner = 16

proc slowClock(): string {.gcsafe.} =
  ## (the Jobs page's query: something slow to fetch -- the time, a second late)
  os.sleep(1000)
  now().format("HH:mm:ss")

proc countPrimes(top: int): Job[int] =
  ## (the primes below `top` counted on another thread: a job)
  job(proc (c: JobCtl): int =
    for n in 2 ..< top:
      if n mod 8192 == 0:
        c.progress(n / top)
        if c.cancelled: return
      var d = 2
      var prime = true
      while d * d <= n:
        if n mod d == 0:
          prime = false
          break
        inc d
      if prime: inc result)

proc topicMapOf(): ForceGraph =
  ## (the Graph page's topic map: the kit, its apps, their parts)
  result = newForceGraph(linkLength = 45)
  let kit = result.addNode("kit", "Retro Nim UI", group = 0)
  for (app, parts) in [("Mail", @["IMAP", "SMTP", "Calendar"]), ("Atelier", @["Layers", "Type", "PSD", "PDF"]),
                       ("Board", @["Shapes", "Arrows"]), ("Files", @["Columns", "Preview"])]:
    let a = result.addNode(app, app, group = 1)
    result.link(kit, a, length = 80)
    for part in parts: result.link(a, result.addNode(app & "/" & part, part, group = 2))

proc mindMapOf(): ForceGraph =
  ## (the Graph page's mind map)
  result = newForceGraph(linkLength = 90, push = 60)
  let trip = result.addNode("trip", "A trip to Salalah", group = 0)
  for (k, kids) in [("Getting there", @["Flight", "Car"]), ("Staying", @["Hotel", "Camp"]),
                    ("Seeing", @["Wadi Darbat", "Mughsail", "Al Baleed"])]:
    let a = result.addNode(k, k, group = 1)
    result.link(trip, a, length = 120)
    for kid in kids: result.link(a, result.addNode(kid, kid, group = 2))

var
  topicMap = topicMapOf()
  topicSel = -1
  mindMap = mindMapOf()
  added = 0

var
  termFind = ""                         # (the Terminal page's find bar)
  termFindOpen = false
  termFindCase = false
  termFound = true

proc newShell() =
  term = newTerminal()
  if not term.spawn():
    term.feed("\e[1mRetro Nim UI's terminal\e[0m\r\n" & term.error & "\r\n" &
              "What an app writes to it (feed) is shown \e[32min its colors\e[0m.\r\n")

proc terminalPage() =
  ## (retroui/terminal: the user's shell in a box; the menu bar's Terminal menu while it is shown,
  ## the app's own items in its right-click menu, a find bar)
  if term == nil: newShell()
  row:
    if term.running: label("Your shell: " & (if term.title.len > 0: term.title else: defaultShell()[0]))
    elif term.error.len == 0: label("The shell ended (" & $term.exitCode & ").")
    spring()
    if button("&Find...", enabled = not termFindOpen): termFindOpen = true
    if button("&Picture"):
      # (a picture in the terminal, as a program shows one by kitty's graphics protocol)
      term.feed("\r\n")
      term.showPicture(GalleryIconPng, rows = 5)
      term.feed("\r\n")
    if button("&New shell", enabled = not term.running): newShell()
  if ui.key == KeyF and ui.mods * {CtrlPressed, ShiftPressed} == {CtrlPressed, ShiftPressed} and
     not ui.keyUsed and canInput():
    # (Ctrl+Shift+F: the find bar -- taken before the terminal sends it on to the shell)
    ui.keyUsed = true
    termFindOpen = true
  if termFindOpen:
    row([-1, 0, 0, 0, 0]):
      # (Enter and Esc in the find box: the next one up, the bar closed -- the terminal's own
      # while it has the keys)
      let inBox = ui.focus == peekId(termFind, "search")
      if inBox: ui.takesEnter = true
      let typed = searchBox(termFind, "Find in the terminal")
      checkbox("Match &case", termFindCase)
      if typed:
        # (as it is typed: the last of it, from the bottom up)
        term.selectNone()
        termFound = termFind.len == 0 or term.findText(termFind, matchCase = termFindCase)
      let back = button("&Previous") or (inBox and keyHit(KeyEnter))
      let on = button("Ne&xt")
      if back or on: termFound = term.findText(termFind, back = not on, matchCase = termFindCase)
      if button("Close") or (inBox and keyHit(KeyEsc)): termFindOpen = false
    if not termFound: label("No more of it.", color = badColor())
  terminalView(term, lines = -1, focusFirst = true, menu = proc () =
    # (the app's own items, between the terminal's Copy, Paste, Select All and its own)
    if menuItem("&Find...", "Ctrl+Shift+F"): termFindOpen = true
    if menuItem("&New Shell", enabled = not term.running): newShell())
  label("Ctrl+Shift+C copies, Ctrl+Shift+V pastes, Ctrl+Shift+F finds; kitty's keys and pictures " &
        "for the programs that ask.", color = ui.theme.gray)

proc surfacesPage() =
  ## (blur, shadow and masks: frosted glass over a picture, a card that floats, a circle)
  row:
    label "&Blur:"
    slider(surfBlur, 0, 40, w = dp(110))
    label "S&hadow:"
    slider(surfShadow, 0, 24, w = dp(110))
    label "&Corners:"
    slider(surfCorner, 0, 40, w = dp(110))
  let area = place(0, dp(300))
  # (what the surfaces are over: bands of color and words)
  for i in 0 ..< area.w div dp(24) + 1:
    let hue = float(i) * 0.35
    fill(rect(area.x + i * dp(24), area.y, dp(12), area.h),
         color(uint8(128 + 120 * sin(hue)), uint8(128 + 120 * sin(hue + 2.1)), uint8(128 + 120 * sin(hue + 4.2))))
  for k in 0 ..< 8:
    text(area.x + dp(10), area.y + dp(12) + k * dp(36), "Frosted glass blurs what is under it", ui.theme.text,
         style(bold = true, size = 1.4))
  pushClip(area)
  var s = frostedSurface()
  s.blur = surfBlur
  s.corner = float(dp(surfCorner))
  s.shadow = dp(surfShadow)
  let glass = rect(area.x + dp(24), area.y + dp(30), min(dp(300), area.w div 2), dp(150))
  drawSurface(glass, s)
  text(glass.x + dp(16), glass.y + dp(16), "frostedSurface()", ui.theme.text, style(bold = true, size = 1.2))
  text(glass.x + dp(16), glass.y + dp(46), "blur " & $surfBlur & ", shadow " & $surfShadow & ", corners " &
       $surfCorner, ui.theme.text)
  let card = rect(glass.x + glass.w + dp(40), area.y + dp(40), dp(180), dp(110))
  drawSurface(card, Surface(face: ui.theme.face, corner: float(dp(surfCorner)), shadow: dp(surfShadow),
                            border: ui.theme.shadow))
  text(card.x + dp(14), card.y + dp(14), "A card that floats", ui.theme.text)
  # (a picture in a circle: masked)
  let ring = rect(card.x + dp(40), card.y + card.h + dp(20), dp(100), dp(100))
  masked(ring, float(ring.w) / 2):
    for y in 0 ..< ring.h div 4:
      fill(rect(ring.x, ring.y + y * 4, ring.w, 4), color(uint8(40 + y * 8), uint8(140), uint8(230 - y * 6)))
    text(ring.x + dp(16), ring.y + ring.h div 2 - dp(8), "masked", color(255, 255, 255), style(bold = true))
  popClip()
  label("In the Glass look the menus, the dialogs and the lists a combo box drops down are frosted " &
        "glass too.", color = ui.theme.gray)

var
  glLight = 0                          # (the Glass page's: 0 dark, 1 light)
  glShow = 1                           # (clear, frosted, solid)
  glPaused = false
  glSecs = 109
  glDay = 5
  glRefreshed = 13
  glSeg = 1
  glAlerts = true
  glVolume = 62

const white = color(255, 255, 255)

proc arcStroke(cx, cy, r: float; quarters: set[0 .. 3]; w: float; c: Color) =
  ## (an arc of a circle, a quarter at a time -- 0 the lower right, then clockwise -- with a soft
  ## glow round it and round ends)
  for q in quarters:
    let qx = if q in {0, 3}: int(cx) else: int(cx - r - w * 4)
    let qy = if q in {0, 1}: int(cy) else: int(cy - r - w * 4)
    pushClip(rect(qx, qy, int(r + w * 4) + 1, int(r + w * 4) + 1))
    for k in 1 .. 3: ring(cx, cy, r, w + float(k) * w * 0.9, withAlpha(c, 16))
    ring(cx, cy, r, w, c)
    popClip()

proc bikeGlyph(r: Rect; c: Color) =
  ## (a bicycle in a few lines)
  let wr = float(r.h) * 0.3
  let y = float(r.y + r.h) - wr - 1
  let x0 = float(r.x) + wr + 1
  let x1 = float(r.x + r.w) - wr - 1
  let w = max(1.2, float(r.h) / 14)
  ring(x0, y, wr, w, c)
  ring(x1, y, wr, w, c)
  let mx = (x0 + x1) / 2
  let top = float(r.y) + float(r.h) * 0.25
  thickLine(x0, y, mx, y, w, c)
  thickLine(mx, y, mx + wr * 0.6, top, w, c)
  thickLine(x0, y, x0 + wr * 0.7, top, w, c)
  thickLine(x0 + wr * 0.7, top, mx + wr * 0.6, top, w, c)
  thickLine(mx + wr * 0.6, top, x1, y, w, c)
  thickLine(x0 + wr * 0.4, top - w * 2, x0 + wr * 1.1, top - w * 2, w, c)

proc gaugeGlyph(r: Rect; c: Color) =
  ## (a speedometer: half a ring and a needle)
  let cx = float(r.x) + float(r.w) / 2
  let cy = float(r.y) + float(r.h) * 0.62
  let rr = float(min(r.w, r.h)) * 0.46
  let w = max(1.2, float(r.h) / 12)
  pushClip(rect(r.x - 2, r.y - 2, r.w + 4, int(cy) - r.y + 2))
  ring(cx, cy, rr, w, c)
  popClip()
  thickLine(cx - rr, cy, cx + rr, cy, w, c)
  thickLine(cx, cy, cx + rr * 0.5, cy - rr * 0.55, w, c)

proc speedCard(cw, ch: int; rad: float; show: GlassShow) =
  ## (a ride: the speed now, the average and the time, the speeds along the way)
  let green = color(46, 209, 106)
  beginMaterialCard(green, show, w = cw, h = ch, radius = rad, pad = dp(28))
  row:
    materialValue("21.8", "km/h", size = 4.8)
    spring()
    bikeGlyph(place(dp(38), dp(28)), materialMuted())
  space(dp(10))
  row:
    gaugeGlyph(place(dp(20), dp(18)), materialMuted())
    materialLabel("Avg. speed:", "30 km/h")
  row:
    icon(nfClock, materialMuted(), size = 1.1)
    materialLabel("Time:", "04:32")
  space(dp(14))
  materialLabel("", "52 km/h", ink = green)
  let chart = place(0, dp(86), fill = true)
  fill(rect(chart.x, chart.y + dp(2), chart.w, 1), withAlpha(green, 150))
  let n = 28
  let step = float(chart.w) / float(n)
  for i in 0 ..< n:
    let t = float(i) / float(n - 1)
    let v = 0.18 + 0.5 * sin(t * PI) * (0.75 + 0.25 * sin(t * 19.0)) + 0.25 * max(0.0, sin(t * 9.0 - 1.2))
    let bh = max(dp(4), int(float(chart.h - dp(10)) * clamp(v, 0.05, 1.0)))
    let bw = max(2, int(step * 0.55))
    let bx = chart.x + int(float(i) * step + (step - float(bw)) / 2)
    roundRect(rect(bx, chart.y + chart.h - bh, bw, bh), float(bw) / 2, green)
  endMaterialCard()

proc recorderCard(cw, ch: int; rad: float; show: GlassShow) =
  ## (a recording: its sound so far, the time, pause and stop)
  let red = color(255, 59, 59)
  beginMaterialCard(red, show, w = cw, h = ch, radius = rad, pad = dp(28))
  let wave = place(0, dp(112), fill = true)
  let mid = wave.y + wave.h div 2
  let played = wave.x + wave.w * 52 div 100
  var x = wave.x
  var i = 0
  while x < played:
    let t = float(i)
    let a = abs(sin(t * 0.7) * cos(t * 0.23)) * (0.35 + 0.65 * float(i mod 7) / 6.0)
    let h = if i mod 9 in {4, 5}: 1 else: max(2, int(float(wave.h div 2) * a))
    let c = if x < wave.x + wave.w div 6: withAlpha(ui.theme.text, 120) else: ui.theme.text
    if h <= 1: fill(rect(x, mid, 2, 1), withAlpha(ui.theme.text, 160))
    else: fill(rect(x, mid - h, max(1, dp(1)), 2 * h), c)
    x += dp(5)
    inc i
  fill(rect(played, wave.y + dp(14), max(1, dp(1)) + 1, wave.h - dp(28)), color(255, 106, 50))
  var dx = played + dp(6)
  while dx < wave.x + wave.w:
    fill(rect(dx, mid, max(1, dp(1)), max(1, dp(1))), materialMuted())
    dx += dp(5)
  space(dp(8))
  row:
    let dot = place(dp(14), dp(46))
    disc(float(dot.x) + float(dp(7)), float(dot.y + dot.h div 2), float(dp(5)), red)
    materialValue("$1:$2" % [align($(glSecs div 60), 2, '0'), align($(glSecs mod 60), 2, '0')],
                  size = 3.4)
    space(dp(6))
    let st = style(mono = true, bold = true, size = 1.2)
    let l = place(textWidth("RECORDING...", st), dp(46))
    text(l.x, l.y + dp(4), if glPaused: "PAUSED" else: "NEW AUDIO", materialMuted(), st)
    text(l.x, l.y + dp(4) + lineHeight(st), if glPaused: "TAP TO GO ON" else: "RECORDING...", materialMuted(), st)
  space(dp(14))
  let d = dp(64)
  let strip = place(0, d, fill = true)
  for k in 0 .. 2:
    block:
      let b = rect(strip.x + (strip.w - d) * k div 2, strip.y, d, d)
      let id = idOf("glassrec:" & $k)
      let hit = interact(id, b)
      if k == 1: glassBlue(b, float(d) / 2, pressed = hit.down)
      else: glassFace(b, hit.down, hovered(b), radius = float(d) / 2)
      let cx = b.x + d div 2
      let cy = b.y + d div 2
      case k
      of 0:
        for (yy, kx) in [(cy - dp(5), cx - dp(6)), (cy + dp(5), cx + dp(4))]:
          fill(rect(cx - dp(12), yy, dp(24), max(1, dp(1)) + 1), ui.theme.text)
          disc(float(kx), float(yy) + 1, float(dp(4)), ui.theme.text)
          disc(float(kx), float(yy) + 1, float(dp(4)) - 2, glassRecipe().body)
      of 1:
        if glPaused:
          polygon([(float(cx - dp(5)), float(cy - dp(9))), (float(cx - dp(5)), float(cy + dp(9))),
                   (float(cx + dp(9)), float(cy))], white)
        else:
          roundRect(rect(cx - dp(8), cy - dp(9), dp(5), dp(18)), float(dp(2)), white)
          roundRect(rect(cx + dp(3), cy - dp(9), dp(5), dp(18)), float(dp(2)), white)
        if hit.clicked: glPaused = not glPaused
      else:
        roundRect(rect(cx - dp(10), cy - dp(10), dp(20), dp(20)), float(dp(4)), ui.theme.text)
        if hit.clicked: glSecs = 0
      if accessOn:
        accessNode(arButton, ["Settings", if glPaused: "Go on" else: "Pause", "Stop"][k], id = id, r = b)
  endMaterialCard()

proc waterCard(cw, ch: int; rad: float; show: GlassShow) =
  ## (water drunk: today's, the goal, the week; a day picked)
  let green = color(46, 209, 106)
  let blue = color(48, 112, 246)
  beginMaterialCard(green, show, w = cw, h = ch, radius = rad, pad = dp(28))
  row:
    materialValue("1.9", "L today", size = 4.8)
    spring()
    let rr = place(dp(54), dp(54))
    let cx = float(rr.x) + float(rr.w) / 2
    let cy = float(rr.y) + float(rr.h) / 2
    ring(cx, cy, float(dp(25)), float(dp(3)), withAlpha(ui.theme.text, 40))
    pushClip(rr)
    let a0 = -PI / 2
    let a1 = a0 + 2 * PI * 0.76
    var k = 0
    while k < 48:
      let t0 = a0 + (a1 - a0) * float(k) / 48
      let t1 = a0 + (a1 - a0) * float(k + 1) / 48
      thickLine(cx + float(dp(25)) * cos(t0), cy + float(dp(25)) * sin(t0),
                cx + float(dp(25)) * cos(t1), cy + float(dp(25)) * sin(t1), float(dp(3)), green)
      inc k
    popClip()
    let st = style(size = 1.05)
    text(int(cx) - textWidth("76%", st) div 2, int(cy) - lineHeight(st) div 2, "76%", ui.theme.text, st)
  space(dp(10))
  materialLabel("Goal", "2.5L", apart = true)
  let line = place(0, dp(6), fill = true)
  for i in 0 ..< line.w:
    let t = abs(float(i) / float(max(1, line.w)) * 2 - 1)
    fill(rect(line.x + i, line.y + dp(2), 1, 1), withAlpha(ui.theme.text, int(150 * (1 - t * t))))
  let bars = place(0, dp(84), fill = true)
  let days = ["S", "M", "T", "W", "T", "F", "S"]
  let drunk = [1.6, 1.1, 0.9, 1.3, 1.7, 2.5, 0.0]
  let colW = bars.w div 7
  fill(rect(bars.x, bars.y + bars.h - 1, bars.w, 1), withAlpha(ui.theme.text, 50))
  for i in 0 ..< 7:
    let bx = bars.x + i * colW + colW * 15 div 100
    let bw = colW * 70 div 100
    let bh = int(float(bars.h - dp(22)) * drunk[i] / 2.5)
    let chosen = i == glDay
    if bh > 0:
      let b = rect(bx, bars.y + bars.h - 1 - bh, bw, bh)
      if chosen:
        roundRect(b, float(dp(4)), blue)
        roundRect(rect(b.x, b.y, b.w, dp(4)), float(dp(2)), green)
        pushClip(rect(b.x, bars.y, b.w, b.y - bars.y))
        var hx = b.x - dp(24)
        while hx < b.x + b.w:
          thickLine(float(hx), float(b.y), float(hx + dp(16)), float(b.y - dp(16)), 1.0, withAlpha(green, 90))
          hx += dp(5)
        popClip()
      else:
        roundRectShaded(b, float(dp(4)), withAlpha(blue, 110), withAlpha(blue, 26))
        roundRect(rect(b.x, b.y, b.w, dp(3)), float(dp(2)), blue)
    let lr = rect(bars.x + i * colW, bars.y + bars.h + dp(4), colW, dp(26))
    let id = idOf("glassday:" & $i)
    if interact(id, rect(lr.x, bars.y, lr.w, lr.y + lr.h - bars.y)).clicked: glDay = i
    let st = style(mono = true, bold = true)
    let tx = lr.x + (lr.w - textWidth(days[i], st)) div 2
    if chosen: roundFrame(rect(lr.x + lr.w div 2 - dp(13), lr.y, dp(26), dp(26)), float(dp(6)), 1,
                          withAlpha(ui.theme.text, 150))
    text(tx, lr.y + (lr.h - lineHeight(st)) div 2, days[i], if chosen: ui.theme.text else: materialMuted(), st)
    if accessOn: accessNode(arButton, days[i], id = id, r = lr, states = (if chosen: {asSelected} else: {}))
  space(dp(28))
  row:
    icon("\u{F058C}", materialMuted(), size = 1.15)
    materialLabel("", "1.7")
    materialLabel("L/day average")
  endMaterialCard()

proc transitCard(cw, ch: int; rad: float; show: GlassShow) =
  ## (the next trains from a station: each line's bullet, where it goes, how soon)
  let green = color(46, 209, 106)
  let red = color(240, 68, 68)
  let orange = color(255, 128, 64)
  beginMaterialCard(green, show, w = cw, h = ch, radius = rad, pad = dp(24))
  row:
    let tst = style(size = 3.4)
    let tr = place(textWidth("Ruwi", tst), lineHeight(tst))
    text(tr.x, tr.y, "Ruwi", ui.theme.text, tst)
    spring()
    let sst = style(size = 1.7)
    let ago = $glRefreshed & " s"
    let ar = place(textWidth(ago, sst), lineHeight(tst))
    text(ar.x, ar.y + (ar.h - lineHeight(sst)) div 2, ago, materialMuted(), sst)
    space(dp(8))
    let b = place(dp(40), dp(40))
    let hit = interact(idOf("glassrefresh"), b)
    glassFace(b, hit.down, hovered(b), radius = float(dp(10)))
    let ist = style(size = 1.2)
    text(b.x + (b.w - textWidth(nfRefresh, ist)) div 2, b.y + (b.h - lineHeight(ist)) div 2, nfRefresh,
         ui.theme.text, ist)
    if hit.clicked: glRefreshed = 0
    if accessOn: accessNode(arButton, "Refresh", id = idOf("glassrefresh"), r = b)
  space(dp(6))
  let trains = [("1", "Qurum Beach", "Westbound", "2m", "", green, 1),
                ("1", "Al Khuwair Souq", "Westbound", "5m", "", Color(), 3),
                ("1", "Mutrah Corniche", "Eastbound", "6m", "", Color(), 2),
                ("2", "Muscat Airport", "Westbound", "8m", "1m delay", orange, 1)]
  for (line, name, way, mins, late, ink, full) in trains:
    let r = place(0, dp(60), fill = true)
    let bd = float(dp(22))
    disc(float(r.x) + bd, float(r.y + r.h div 2), bd, red)
    let bst = style(bold = true, size = 1.8)
    text(r.x + int(bd) - textWidth(line, bst) div 2, r.y + (r.h - lineHeight(bst)) div 2, line, white, bst)
    let nx = r.x + int(2 * bd) + dp(12)
    let nst = style(size = 1.65)
    let tst = style(size = 1.75)
    let tw = textWidth(mins, tst)
    text(nx, r.y + dp(4), ellipsize(name, r.x + r.w - nx - tw - dp(12), nst), ui.theme.text, nst)
    let sy = r.y + dp(4) + lineHeight(nst) + dp(2)
    let barC = if full == 3: red elif full == 2: orange else: green
    for k in 0 .. 2:
      roundRect(rect(nx + k * dp(5), sy + dp(2), dp(3), dp(14)), 1.5,
                if k < full: barC else: withAlpha(ui.theme.text, 50))
    text(nx + dp(20), sy, way, materialMuted(), style(size = 1.3))
    text(r.x + r.w - tw, r.y + dp(4), mins, if ink.a != 0: ink else: ui.theme.text, tst)
    if late.len > 0:
      let lst = style(size = 1.3)
      text(r.x + r.w - textWidth(late, lst), sy, late, orange, lst)
    if accessOn: accessNode(arLabel, "Line " & line & ", " & name & ", " & way & ", " & mins &
                            (if late.len > 0: ", " & late else: ""), id = 0, r = r)
  endMaterialCard()

proc glassPage() =
  ## (the glass material: four cards on it, dark and light, and the kit's own controls on it)
  row:
    segmented(["Dark", "Light"], glLight)
    space(dp(10))
    segmented(["Clear", "Frosted", "Solid"], glShow)
  # (the numbers of the one shown, changed as you go: its band of light and its glow)
  let recipe = if glLight == 0: addr glassRecipeDark else: addr glassRecipeLight
  var band = int(recipe.band * 100 + 0.5)
  var glow = int(recipe.glow * 100 + 0.5)
  row:
    label "&Band:"
    if slider(band, 0, 90, w = dp(90)): recipe.band = float(band) / 100
    label "Gl&ow:"
    if slider(glow, 0, 60, w = dp(90)): recipe.glow = float(glow) / 100
  if not glPaused and ui.frameNo mod 60 == 0: inc glSecs
  if ui.frameNo mod 60 == 0: inc glRefreshed
  let show = GlassShow(glShow)
  let wasLook = uiLook
  uiLook = lookGlass
  withTheme(if glLight == 0: GlassDark else: GlassLight):
    let page = if glLight == 0: color(26, 26, 26) else: color(214, 216, 220)
    let gap = dp(28)
    let avail = max(dp(200), layoutWidth())
    let cw = min(dp(340), avail - 2 * gap)
    let cols = max(1, min(2, (avail - gap) div (cw + gap)))
    let ch = dp(370)
    let rowsN = (4 + cols - 1) div cols
    let area = place(0, rowsN * (ch + gap) + gap + dp(150), fill = true)
    fill(area, page)
    # (what is behind the cards: arcs of light, so the glass has something to show through)
    let ink = if glLight == 0: color(255, 255, 255) else: color(40, 42, 46)
    pushClip(area)
    let cx = float(area.x + area.w div 2)
    let cy = float(area.y + (rowsN * (ch + gap)) div 2)
    for i in 0 .. 4:
      let r = float(dp(120 + i * 70))
      let qs: set[0 .. 3] = case i mod 3
                            of 0: {0, 3}
                            of 1: {1, 2}
                            else: {2, 3}
      arcStroke(cx + float(dp(i * 6)), cy, r, qs, float(max(2, dp(3))), withAlpha(ink, 235))
      ring(cx, cy, r + float(dp(30)), float(max(2, dp(3))), withAlpha(ink, 18))
    popClip()
    let x0 = area.x + (area.w - cols * cw - (cols - 1) * gap) div 2
    for k in 0 .. 3:
      let cr = rect(x0 + (k mod cols) * (cw + gap), area.y + gap + (k div cols) * (ch + gap), cw, ch)
      pushFrame(rect(cr.x, cr.y, cr.w, 0))
      let rad = float(cw) * 0.12
      case k
      of 0: speedCard(cw, ch, rad, show)
      of 1: recorderCard(cw, ch, rad, show)
      of 2: waterCard(cw, ch, rad, show)
      else: transitCard(cw, ch, rad, show)
      discard popFrame()
    # (the kit's own controls on a card of it: the chosen part in its accent)
    let cr = rect(x0, area.y + gap + rowsN * (ch + gap), cols * cw + (cols - 1) * gap, dp(120))
    pushFrame(rect(cr.x, cr.y, cr.w, 0))
    beginMaterialCard(color(10, 132, 255), show, h = dp(110))
    materialLabel("The kit's controls on it")
    row:
      segmented(["Day", "Week", "Month"], glSeg)
      space(dp(10))
      toggle("Alerts", glAlerts)
    row:
      slider(glVolume, 0, 100, w = dp(150))
      space(dp(10))
      discard button("Save", isDefault = true)
      discard button("Cancel")
    endMaterialCard()
    discard popFrame()
  uiLook = wasLook
  label("The glass material (glassMaterial): one flat body, a band of light along it, the accent " &
        "glowing up from under its foot, a fine grain and a hairline rim; what is behind it shows " &
        "through clear, frosted or not at all. Its numbers are glassRecipeDark and glassRecipeLight.",
        color = ui.theme.gray)

var
  stPick = 0                           # (the Styles page's)
  stOn = true
  stLevel = 50
  stDial = 0.25
  stWide = false
  stApplied = 0
  picTurn = 0.0                        # (the Pictures page's)
  picStill = 1
  picNeedle = 0.0
  picDrawn = 0
  picCovers: seq[Bitmap]
  bareOn = false                       # (the Bare window page's)
  clearOn = false
  floatOn = false
  floatTall = false
  lookPick = 0
  sessionsAt = 0.0                     # (the Media page's)
  sessionsNow: seq[MediaSession]

proc stylesPage() =
  ## (control styles app-wide and for a block, a control of one's own, eased values)
  let pill = ControlStyle(face: paint(color(52, 54, 60), color(36, 38, 42)), ink: color(240, 240, 242),
                          selected: paint(color(255, 92, 70)), knob: paint(color(250, 250, 250)),
                          radius: 999, shadow: 4, border: color(90, 92, 98), text: style(bold = true))
  let flat = ControlStyle(face: paint(color(232, 236, 244)), ink: color(30, 40, 60),
                          selected: paint(color(30, 120, 240)), radius: 6, border: color(180, 190, 210))
  adaptive(320):
    group "For a block (styled)":
      styled(buttonStyle, pill):
        styled(segmentStyle, pill):
          styled(switchStyle, pill):
            styled(sliderStyle, pill):
              row:
                discard button("Play", isDefault = true)
                discard button("Queue")
              segmented(["Songs", "Albums", "Radio"], stPick)
              row:
                toggle("Shuffle", stOn)
                slider(stLevel, 0, 100, w = dp(140))
    group "App-wide (buttonStyle and the others)":
      segmented(["The look's", "Flat", "Pill"], stApplied)
      let st = case stApplied
               of 1: flat
               of 2: pill
               else: ControlStyle()
      styled(buttonStyle, st):
        styled(segmentStyle, st):
          styled(switchStyle, st):
            row:
              discard button("OK", isDefault = true)
              discard button("Cancel")
            row:
              toggle("Alerts", stOn)
      label("An app sets them once (buttonStyle = pill); a block's own with styled(...).",
            color = ui.theme.gray)
    group "A control of one's own (control)":
      # (a dial: Tab reaches it, the arrows turn it, a screen reader reads it as a slider)
      row:
        let r = place(dp(72), dp(72))
        let hit = control(idOf("styles:dial"), r, arSlider, "Volume", $int(stDial * 100) & "%")
        if hit.focused and canInput():
          if keyHit(KeyRight) or keyHit(KeyUp): stDial = min(1.0, stDial + 0.05)
          if keyHit(KeyLeft) or keyHit(KeyDown): stDial = max(0.0, stDial - 0.05)
        if hit.down:
          let a = arctan2(float(ui.my - (r.y + r.h div 2)), float(ui.mx - (r.x + r.w div 2)))
          stDial = clamp((a + PI) / (2 * PI), 0.0, 1.0)
        let cx = float(r.x + r.w div 2)
        let cy = float(r.y + r.h div 2)
        disc(cx, cy, float(r.w) / 2, if hit.hover: mixColor(ui.theme.face, ui.theme.text, 0.08) else: ui.theme.face)
        ring(cx, cy, float(r.w) / 2 - 1, 2, ui.theme.gray)
        let a = stDial * 2 * PI - PI
        thickLine(cx, cy, cx + cos(a) * float(r.w) * 0.38, cy + sin(a) * float(r.w) * 0.38, 3, accentColor())
        if hit.focused: focusDots(inset(r, -3))
        col:
          label("Volume " & $int(stDial * 100) & "%")
          label("Drag it, or Tab to it and use the arrows.", color = ui.theme.gray)
    group "Eased values (easedTo)":
      if button(if stWide: "&Narrow" else: "&Widen"): stWide = not stWide
      for (curve, name) in [(cvCubic, "cubic"), (cvBack, "back"), (cvBounce, "bounce")]:
        let v = easedTo(if stWide: 1.0 else: 0.1, 600, curve, key = name)
        let r = place(0, dp(14), fill = true)
        fill(rect(r.x, r.y, int(float(r.w) * clamp(v, 0.0, 1.1)), r.h), ui.theme.select)
      label("Frames only while they move; at once with less movement asked.", color = ui.theme.gray)

var roundPic: Bitmap

proc picturesPage() =
  ## (a canvas's still layer, turned pictures, drawing made into a picture; 0.87: a round
  ## picture, a marquee)
  adaptive(340):
    group "A round picture, turned, and a marquee":
      if roundPic == nil:
        roundPic = newBitmap(96, 96)
        for y in 0 ..< 96:
          for x in 0 ..< 96:
            roundPic.px[y * 96 + x] = 0xFF000000'u32 or (uint32(x * 2 + 40) shl 16) or
                                      (uint32(y * 2 + 30) shl 8) or uint32(200 - x)
        changed(roundPic)
      let r = place(0, dp(110), fill = true)
      drawBitmapRound(roundPic, float(r.x + dp(56)), float(r.y + dp(55)), float(dp(50)),
                      angle = float(ui.now mod 6000) / 6000 * 2 * PI)
      wakeInShown(r, 33)
      marqueeText(rect(r.x + dp(120), r.y + dp(45), max(dp(80), r.w - dp(130)), lineHeight()),
                  "Ruwi to Mutrah Corniche, the 7:40 train -- on time, platform 2", key = "pictures")
      label("drawBitmapRound turns a picture cut into a disc; marqueeText glides when it doesn't fit.",
            color = ui.theme.gray)
    group "A canvas's still layer (layer)":
      picNeedle = (sin(float(ui.now) / 700) + 1) / 2
      wakeIn(16)
      canvas2d(ctx, 0, 140):
        let w = ctx.width
        ctx.layer("scale", picStill, back):
          inc picDrawn
          let g = back.createLinearGradient(0, 0, 0, 140)
          g.addColorStop(0, "#1c1e22")
          g.addColorStop(1, "#0e0f11")
          back.fillStyle = g
          back.fillRect(0, 0, w, 140)
          back.strokeStyle = "#8a8f98"
          for i in 0 .. 20:
            back.lineWidth = if i mod 5 == 0: 2 else: 1
            back.beginPath()
            back.moveTo(20 + float(i) * (w - 40) / 20, 110)
            back.lineTo(20 + float(i) * (w - 40) / 20, if i mod 5 == 0: 70.0 else: 90.0)
            back.stroke()
        ctx.fillStyle = "#ff5c46"
        ctx.fillRect(20 + picNeedle * (w - 40) - 2, 30, 4, 84)
      row:
        label("The scale drawn " & $picDrawn & " times")
        if button("&Draw it again"): inc picStill
    group "Turned and scaled (drawBitmapTurned)":
      picTurn += 0.03
      wakeIn(16)
      let tr = place(0, dp(140), fill = true)
      if picCovers.len == 0:
        # (three records: a label in the middle, grooves round it)
        for i in 0 ..< 3:
          let b = newBitmap(96, 96)
          let lab = [color(236, 128, 44), color(40, 120, 200), color(60, 170, 140)][i]
          for y in 0 ..< 96:
            for x in 0 ..< 96:
              let d = sqrt(float((x - 48) * (x - 48) + (y - 48) * (y - 48)))
              let c = if d > 47: Color() elif d < 3: color(20, 20, 20)
                      elif d < 16: (if x < 48: lab else: mixColor(lab, color(255, 255, 255), 0.3))
                      elif int(d) mod 3 == 0: color(46, 48, 52) else: color(24, 25, 28)
              b.px[y * 96 + x] = (uint32(c.a) shl 24) or (uint32(c.r) shl 16) or (uint32(c.g) shl 8) or uint32(c.b)
          b.opaque = false
          b.changed()
          picCovers.add b
      for i in 0 .. 2:
        let k = 0.75 + 0.25 * sin(picTurn + float(i))
        drawBitmapTurned(picCovers[i], float(tr.x + tr.w * (i * 2 + 1) div 6), float(tr.y + tr.h div 2),
                         float(dp(90)) * k, float(dp(90)) * k, picTurn * float(i + 1) * 0.5)
    group "Drawing made into a picture (offscreen)":
      let pr = place(0, dp(60), fill = true)
      let half = rect(pr.x, pr.y, pr.w div 2 - dp(4), pr.h)
      let pic = offscreen(half):
        pushFrame(rect(half.x + dp(6), half.y + dp(10), half.w - dp(12), 0))
        discard button("A button, as a picture")
        discard popFrame()
      drawBitmap(half, pic)                # (as it is, where the button is: it takes clicks there)
      drawBitmapTurned(pic, float(pr.x + pr.w * 3 div 4), float(pr.y + pr.h div 2),
                       float(half.w) * 0.9, float(half.h) * 0.9, sin(picTurn) * 0.15, 200)
      label("Left: the button's picture where the button is (it takes the clicks). Right: the " &
            "same picture, turned.", color = ui.theme.gray)

proc barePage() =
  ## (a bare window, a clear window, floating over the other apps, the look switched)
  adaptive(320):
    group "The window":
      if checkbox("Bare: no title bar, no padding", bareOn): setBareWindow(bareOn)
      if checkbox("C&lear where the app draws nothing", clearOn):
        if not setTransparentWindow(clearOn):
          clearOn = false
          status = "This system cannot make the window clear"
      if checkbox("Float over the other apps", floatOn):
        if floatOn and not canFloat():
          floatOn = false
          askToFloat()
          status = "Allow the app to display over other apps, then try again"
        elif not setFloatingWindow(floatOn, 360, 220, 360, 420):
          floatOn = false
          status = "This system cannot float the window"
      if floatOn and checkbox("Taller (the picture &keeps its size)", floatTall):
        setFloatingSize(360, if floatTall: 420 else: 220)
      label("Floating: a press beside the controls drags the window.", color = ui.theme.gray)
    group "The look (setLook)":
      if segmented(["Classic", "Glass", "Gloss", "Harmony", "Web", "Lumen"], lookPick):
        setLook([lookClassic, lookGlass, lookGloss, lookHarmony, lookWeb, lookLumen][lookPick])
      label("The look and its colors change together, as light or dark as before.",
            color = ui.theme.gray)
    group "Room left (remainingH)":
      let left = remainingH()
      label($left & " pixels left below here" & (if bareWindow(): " (bare: all of it)" else: ""))

proc mediaPage() =
  ## (what the other apps play: mediaSessions, pressSession)
  if epochTime() - sessionsAt > 1:
    sessionsAt = epochTime()
    sessionsNow = mediaSessions()
  wakeIn(1000)
  if not canSeeSessions():
    label "This app cannot see the other apps' media here."
    label("On Android the user gives it Notification access; on Linux it reads the players on " &
          "the session bus (MPRIS). Elsewhere there is none to read.", color = ui.theme.gray)
    when defined(android):
      if button("&Allow notification access..."): askToSeeSessions()
    return
  if sessionsNow.len == 0:
    label "No other app is playing."
    label("Play something in another app: it shows here, with its buttons.", color = ui.theme.gray)
  for s in sessionsNow:
    group s.app:
      label(if s.title.len > 0: s.title else: "(no title)", bold = true)
      if s.artist.len > 0: label s.artist & (if s.album.len > 0: " -- " & s.album else: "")
      if s.durationMs > 0:
        progress(s.positionMs / s.durationMs, showText = false)
      row:
        if toolButton(nfStepBackward, "Previous", enabled = s.canPrevious): pressSession(s, mkPrevious)
        if toolButton((if s.playing: nfPause else: nfPlay), (if s.playing: "Pause" else: "Play")): pressSession(s, mkPlayPause)
        if toolButton(nfStepForward, "Next", enabled = s.canNext): pressSession(s, mkNext)
        for a in s.actions:
          if button(a.label): pressSessionAction(s, a.id)

var
  phSize = 1
  phDay = date(2026, 11, 25)
  phHour = 9
  phMinute = 30
  phCups = 2
  phPage = 0
  phSheet, phBottom, phPop, phPaid, phAlert, phWifi, phAir = false
  phTodo = @["Call the bank", "Book the hall", "Send the plan"]
  phDone = @[false, false, true]
  phEditing = false
  phEq = [4, 2, 0, 3, 5]
  phStars = 4
  phCovers: seq[Bitmap]
  phFlow = 2
  phMenu = false
  phPlace = 0
  phFind = ""
  phServer = 0
  phAt: Rect
  phNote = "Swipe a row to the left (or drag it with the mouse) for its actions."
  phName = ""
  phEmail = "sultan@"
  phCode = ""
  phMail = @[("Al Noor Trading", "Invoice 1042, paid"), ("Sohar Port", "Shipment at the gate"),
             ("Nizwa Dates", "Order for the fair"), ("Salalah Frankincense", "Samples sent")]

proc phonePage() =
  ## (retroui/mobile: a navigation bar, a search bar, rows in groups, wheels, a number with - and +,
  ## page dots, rows with actions behind them, an action sheet, an alert, a bottom sheet, a popover
  ## -- in every look)
  case navBar("Inbox", back = "Mail", action = "Edit")
  of npBack: status = "Back to Mail"
  of npAction: phSheet = true
  of npNone: discard
  searchBar(phFind, "Search the settings")
  adaptive(300):
    group "tableGroup, tableRow, tableSwitch, tableButton":
      tableGroup "":
        tableSwitch("Airplane Mode", phAir, glyph = nfBolt, tint = color(255, 140, 0))
        tableSwitch("Wi-Fi", phWifi, glyph = nfWifi, tint = color(40, 120, 230))
        if tableRow("Bluetooth", "On", taChevron, glyph = nfBluetooth, tint = color(40, 120, 230), count = "2").clicked:
          status = "Bluetooth"
      tableGroup("DNS", "A tap picks one; its info button tells more."):
        for i, n in ["Cloudflare", "Quad9", "AdGuard"]:
          let h = tableRow(n, ["12 ms", "18 ms", "21 ms"][i], if i == phServer: taCheck else: taInfo, key = n)
          if h.clicked: phServer = i
          if h.info: status = "About " & n
      tableGroup "":
        if tableButton("Reset Settings...", destructive = true): phAlert = true
    group "wheelPicker, dateWheels, timeWheels":
      row:
        wheelPicker(["Small", "Medium", "Large", "Family", "Party"], phSize, label = "Size")
        timeWheels(phHour, phMinute, minuteStep = 5)
      dateWheels(phDay)
      label(["Small", "Medium", "Large", "Family", "Party"][phSize] & ", " & $phDay.day & " " &
            monthNames[phDay.month - 1] & " " & $phDay.year & ", " & $phHour & ":" &
            (if phMinute < 10: "0" else: "") & $phMinute, color = ui.theme.gray)
    group "swipeRow, quantity, pageDots":
      for i in countdown(phMail.high, 0):
        let hit = swipeRow(phMail[i][0], ["Archive", "Delete"], detail = phMail[i][1],
                           glyph = nfEnvelope, key = "mail" & phMail[i][0])
        if hit.clicked: phNote = "Opened " & phMail[i][0]
        if hit.action >= 0:
          phNote = (if hit.action == 0: "Archived " else: "Deleted ") & phMail[i][0]
          phMail.delete(i)
      if phMail.len == 0 and button("&Bring them back"):
        phMail = @[("Al Noor Trading", "Invoice 1042, paid"), ("Sohar Port", "Shipment at the gate"),
                   ("Nizwa Dates", "Order for the fair"), ("Salalah Frankincense", "Samples sent")]
      label(phNote, color = ui.theme.gray)
      row:
        label "C&ups:"
        quantity(phCups, 1, 12, label = "Cups")
      pageDots(phPage, 5)
    group "inputField, codeInput, dropZone":
      # (a form's fields: what is wrong said once a box is left; Save shows every box's)
      inputField("Name", phName, icon = nfUser, required = true)
      inputField("Email", phEmail, caption = "We never share it", icon = nfEnvelope,
                 check = proc (s: string): string =
                   (if '@' notin s or '.' notin s.split('@')[^1]: "An address like name@example.com" else: ""))
      codeInput(phCode, 6)
      if button("&Save", isDefault = true):
        checkFields()
        status = if phName.len > 0 and phCode.len == 6: "Saved" else: "Some boxes need a look"
      let dz = dropZone(hint = "PNG, JPG or PDF")
      if dz.files.len > 0: status = $dz.files.len & " file(s) dropped"
      if dz.browse: status = "Browse for a file"
    group "cardShelf":
      # (a shelf the finger slides sideways, a card tapped opens it)
      var cards: seq[ShelfCard]
      for (n, g) in [("Morning Mix", nfMusic), ("Road Trip", nfGlobe), ("Oud", nfMusic), ("Focus", nfBook),
                     ("Sohar Nights", nfMoon), ("Workout", nfBolt)]:
        cards.add (n, "Playlist", Bitmap(nil), g)
      let k = cardShelf(cards, "gallery")
      if k >= 0: status = "Opened " & cards[k].title
      label("On a touch screen a page pulled down past its top asks for fresh content (pullRefresh); " &
            "its ends stretch and spring back; a long one has a thumb to drag.", color = ui.theme.gray)
      row:
        if button("&Action sheet..."): phSheet = true
        if button("Botto&m sheet..."): phBottom = true
        if button("Pop&over..."): phPop = true
        phAt = ui.lastRect
    group "roundButton, messageBubble, clockFace":
      row:
        if roundButton(rkRemove, "Remove"): status = "Remove"
        if roundButton(rkAdd, "Add"): status = "Add"
        if roundButton(rkDetail, "More"): status = "More"
        if roundButton(rkInfo, "About"): status = "About"
      messageBubble("Is the shipment at the gate?", bkTheirs)
      messageBubble("Yes, since nine.", bkMine, time = "Delivered")
      row:
        clockFace(9, 41, 30, label = "Sohar")
        clockFace(21, 41, 30, night = true, label = "Tokyo")
    group "slideToConfirm, bigButton":
      if slideToConfirm("slide to send the report"): status = "Sent"
      row([-1, -1]):
        if bigButton("Start", btGreen): status = "Start"
        if bigButton("Stop", btRed): status = "Stop"
    group "appIcon, texture":
      row:
        if appIcon(nfEnvelope, "Mail", tint = color(36, 112, 216), badge = "3"): status = "Mail"
        if appIcon(nfCalendar, "Calendar", tint = color(200, 40, 40)): status = "Calendar"
        if appIcon(nfMusic, "Music", tint = color(240, 120, 20)): status = "Music"
      let tr = canvas(0, dp(70))
      let tw = (tr.w - 3 * dp(6)) div 4
      for i, k in [txLinen, txPaper, txFelt, txLeather]:
        texture(rect(tr.x + i * (tw + dp(6)), tr.y, tw, tr.h), k)
    group "checkRow, editRow":
      tableGroup "":
        for i in 0 ..< phTodo.len:
          let h = checkRow(phTodo[i], phDone[i], detail = (if i == 0: "Today" else: ""), flagged = i == 1,
                           key = "todo" & $i)
          if h.toggled: status = phTodo[i] & (if phDone[i]: ": done" else: ": not done")
      if button(if phEditing: "Done" else: "Edit"): phEditing = not phEditing
      if phEditing:
        tableGroup "":
          var e: RowEdit
          for i, t in phTodo:
            let x = editRow(t, i)
            if x.kind != reNone: e = x
          case e.kind
          of reDelete:
            status = "Deleted " & phTodo[e.index]
            phTodo.delete(e.index)
            phDone.delete(e.index)
          of reMove:
            let (t, d) = (phTodo[e.index], phDone[e.index])
            phTodo.delete(e.index)
            phDone.delete(e.index)
            phTodo.insert(t, e.to)
            phDone.insert(d, e.to)
          of reNone: discard
    group "vslider, ratingStars":
      row:
        for i, name in ["62", "250", "1k", "4k", "16k"]:
          if vslider(phEq[i], -12, 12, h = dp(110), label = name): status = name & " Hz: " & $phEq[i] & " dB"
      if ratingStars(phStars): status = $phStars & " stars"
    group "coverFlow":
      if phCovers.len == 0:
        for i in 0 ..< 6:
          let b = newBitmap(64, 64)
          let c0 = [color(236, 128, 44), color(40, 120, 200), color(250, 210, 90), color(60, 170, 140),
                    color(170, 120, 220), color(230, 70, 70)][i]
          for y in 0 ..< 64:
            let c = mixColor(c0, color(20, 20, 30), y / 90)
            for x in 0 ..< 64:
              b.px[y * 64 + x] = 0xFF000000'u32 or (uint32(c.r) shl 16) or (uint32(c.g) shl 8) or uint32(c.b)
          b.changed()
          phCovers.add b
      let o = coverFlow(phCovers, phFlow, ["Morning Tide", "Desert Roads", "Old Harbour", "Night Market",
                                           "Mountain Air", "Blue Hours"], h = dp(220))
      if o >= 0: status = "Opened album " & $(o + 1)
    group "sideMenu":
      label "The app's places, sliding out from the left (a tap beside it, Esc or Back close it)."
      if button("Open the Side Menu"): phMenu = true
  sideMenu(phMenu, 260):
    sideMenuHeader("Listen")
    for i, (name, g) in [("Home", nfHome), ("Radio", nfWifi), ("Library", nfList)]:
      if sideMenuItem(name, g, if i == 1: "4" else: "", selected = phPlace == i):
        phPlace = i
        phMenu = false
        status = name
    sideMenuHeader("Options")
    if sideMenuItem("Settings", nfCog, selected = phPlace == 3):
      phPlace = 3
      phMenu = false
      status = "Settings"
  case actionSheet(phSheet, "Inbox", ["Mark all as read", "Move to Archive", "Delete all"], destructive = 2)
  of 0: status = "All read"
  of 1: status = "All moved"
  of 2: status = "All deleted"
  else: discard
  bottomSheet(phBottom, "Filters"):
    checkbox "&Paid only", phPaid
    row:
      label "Cups:"
      quantity(phCups, 1, 12, label = "Cups in the filter")
    if button("&Apply", isDefault = true): phBottom = false
  case alertBox(phAlert, "Reset all settings?", "They go back to how they came.", ["Cancel", "Reset"], cancel = 0)
  of 1: status = "Settings reset"
  else: discard
  popover(phPop, phAt, 240):
    label "Saved two minutes ago"
    if button("&Copy link"):
      status = "Link copied"
      phPop = false

proc graphPage() =
  ## (retroui/forcegraph: graphs that lay themselves out)
  adaptive(340):
    group "graphView: a topic map":
      discard graphView(topicMap, dp(260), topicSel)
      row:
        if button("&Add a node"):
          inc added
          let to = if topicSel >= 0: topicSel else: topicMap.find("kit")
          topicMap.link(to, topicMap.addNode("new" & $added, "New " & $added, group = 3))
        if button("&Shake"):
          for i in 0 ..< topicMap.len:
            topicMap.x[i] += float((i * 37) mod 61 - 30)
            topicMap.y[i] += float((i * 53) mod 61 - 30)
          topicMap.reheat()
      label((if topicSel >= 0: "Selected: " & topicMap.nodes[topicSel].label
             else: "Drag a node: the others make room."), color = ui.theme.gray)
    group "graphView(look = nlBox): a mind map":
      discard graphView(mindMap, dp(260), look = nlBox)
      label("Settles by itself; frames only while it moves.", color = ui.theme.gray)

const GalleryLottie = """{"v":"5.7.0","fr":30,"ip":0,"op":60,"w":100,"h":100,"layers":[
 {"ty":4,"ind":1,"ip":0,"op":60,"st":0,"sr":1,
  "ks":{"p":{"a":0,"k":[50,50]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"o":{"a":0,"k":100},
        "r":{"a":1,"k":[{"t":0,"s":[0],"o":{"x":0,"y":0},"i":{"x":1,"y":1}},{"t":60,"s":[360]}]}},
  "shapes":[{"ty":"el","p":{"a":0,"k":[0,0]},"s":{"a":0,"k":[70,70]}},
            {"ty":"tm","s":{"a":0,"k":0},"e":{"a":1,"k":[{"t":0,"s":[10],"o":{"x":0.4,"y":0},"i":{"x":0.6,"y":1}},
                                                     {"t":30,"s":[80]},{"t":60,"s":[10]}]},"o":{"a":0,"k":0},"m":1},
            {"ty":"st","c":{"a":0,"k":[0.2,0.5,0.9,1]},"o":{"a":0,"k":100},"w":{"a":0,"k":8},"lc":2,"lj":2}]},
 {"ty":1,"ind":2,"ip":0,"op":60,"st":0,"sr":1,"sc":"#e07828","sw":100,"sh":100,
  "masksProperties":[{"mode":"a","inv":false,"pt":{"a":1,"k":[
    {"t":0,"s":[{"c":true,"v":[[40,40],[60,40],[60,60],[40,60]],"i":[[0,0],[0,0],[0,0],[0,0]],"o":[[0,0],[0,0],[0,0],[0,0]]}],"o":{"x":0.4,"y":0},"i":{"x":0.6,"y":1}},
    {"t":30,"s":[{"c":true,"v":[[46,46],[54,46],[54,54],[46,54]],"i":[[0,0],[0,0],[0,0],[0,0]],"o":[[0,0],[0,0],[0,0],[0,0]]}]},
    {"t":60,"s":[{"c":true,"v":[[40,40],[60,40],[60,60],[40,60]],"i":[[0,0],[0,0],[0,0],[0,0]],"o":[[0,0],[0,0],[0,0],[0,0]]}]}]}}],
  "ks":{"p":{"a":0,"k":[0,0]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},"o":{"a":0,"k":100}}}]}"""

proc motionPage() =
  ## (retroui/motion: springs, in and out, glides, drag and snap, one after another, a simulation)
  label("With less movement asked (the system's setting, or Smooth scrolling off) each is at its " &
        "end at once; the simulation goes on.", color = ui.theme.gray)
  adaptive(300):
    group "sprung: a spring":
      if button(if springOver: "&Back" else: "&Go", w = dp(80)): springOver = not springOver
      let lane = place(0, dp(56))
      let span = float(lane.w - dp(28))
      for i, (spec, name) in [(springSmooth, "smooth"), (springBouncy, "bouncy")]:
        let x = sprung(if springOver: span else: 0.0, spec, key = name)
        fill(rect(lane.x + int(x), lane.y + i * dp(30), dp(28), dp(24)), ui.theme.select)
      label("Pressed again half way, it turns with the speed it has.", color = ui.theme.gray)
    group "presence: in, and out before it is gone":
      if button(if noteShown: "&Hide the note" else: "Show a &note"): noteShown = not noteShown
      let room = place(0, dp(40))
      let p = presence(noteShown, 220)
      if p.present:
        pushClip(room)
        let n = rect(room.x, room.y + int(mix(-dp(40).float, 0.0, p.t)), min(room.w, dp(240)), dp(32))
        fill(n, ui.theme.tip)
        box(n, ui.theme.frame)
        text(n.x + dp(8), n.y + dp(9), "Saved. (Still drawn while it goes.)", ui.theme.tipText)
        popClip()
    group "glided: the layout moved them":
      if button("&Move the first down"): glideRows = glideRows[1 .. ^1] & glideRows[0]
      for name in glideRows:
        let r = glided(place(0, dp(22)), key = name)
        fill(r, ui.theme.face2)
        box(r, ui.theme.shadow)
        text(r.x + dp(6), r.y + dp(4), name, ui.theme.text)
    group "dragSnap: dragged, thrown, snapped":
      let field = place(0, dp(120))
      box(field, ui.theme.shadow)
      let sz = dp(36)
      let points = [(field.x + dp(8), field.y + dp(8)), (field.x + field.w - sz - dp(8), field.y + dp(8)),
                    (field.x + (field.w - sz) div 2, field.y + field.h - sz - dp(8))]
      for pt in points: box(rect(pt[0], pt[1], sz, sz), ui.theme.gray)
      let d = dragSnap(rect(points[0][0], points[0][1], sz, sz), points)
      fill(d.r, if d.dragging: ui.theme.select else: color(200, 120, 40))
      if d.dropped: dropAt = d.snapped
      label((if dropAt < 0: "Drag the square, or throw it" else: "At point " & $(dropAt + 1)),
            color = ui.theme.gray)
    group "staggered: one after another":
      if button("&Again"): inc staggerRound
      for i in 0 ..< 5:
        let a = staggered(i, key = $staggerRound)
        let bar = place(0, dp(12))
        fill(rect(bar.x, bar.y, int(float(bar.w) * a * (0.45 + 0.11 * i.float)), bar.h), ui.theme.select)
    group "fixedSteps: a simulation":
      if button(if ballOn: "Pa&use" else: "&Run", w = dp(80)): ballOn = not ballOn
      let area = place(0, dp(100))
      box(area, ui.theme.shadow)
      let size = dp(14).float
      let (w, h) = (float(area.w) - size, float(area.h) - size)
      let st = fixedSteps(10, running = ballOn)
      for _ in 0 ..< st.n:
        # (100 steps a second, whatever the frame rate: a ball that falls and bounces)
        ballWas = ball
        ball.vy += 900 * 0.01
        ball.x += ball.vx * 0.01
        ball.y += ball.vy * 0.01
        if ball.x < 0 or ball.x > w:
          ball.vx = -ball.vx
          ball.x = clamp(ball.x, 0, w)
        if ball.y > h:
          ball.vy = -ball.vy * 0.9
          ball.y = h
      let x = mix(ballWas.x, ball.x, st.alpha)
      let y = mix(ballWas.y, ball.y, st.alpha)
      disc(float(area.x) + x + size / 2, float(area.y) + y + size / 2, size / 2, ui.theme.select)
    group "played: timed steps, forward and back":
      block:
        if button(if motionDoor: "&Close" else: "&Open", w = dp(80)): motionDoor = not motionDoor
        # (the bar grows, then the dot drops in with a bounce; closing, the dot first)
        let v = played(motionDoor, [tween(0, 1, 450, cvExpo), tween(0, 1, 500, cvBounce)])
        let lane = place(0, dp(56))
        fill(rect(lane.x, lane.y, int(float(lane.w) * v[0]), dp(16)), ui.theme.select)
        let d = dp(16)
        disc(float(lane.x + lane.w - d), float(lane.y + dp(16) + d div 2) + mix(-dp(16).float, dp(20).float, v[1]),
             d / 2, color(200, 120, 40))
        let spin = played(true, [tween(0, 2 * PI, 1600, cvLinear)], loop = true)[0]
        let c = place(0, dp(30))
        for k in 0 ..< 8:
          let a = spin + k.float * PI / 4
          disc(float(c.x + dp(15)) + cos(a) * dp(10).float, float(c.y + dp(15)) + sin(a) * dp(10).float,
               dp(2).float + k.float * 0.3, ui.theme.text)
    group "travelled: from the list to its own box":
      block:
        let names = ["Mail", "Files", "Atelier"]
        let big = place(0, dp(60))
        box(big, ui.theme.shadow)
        for i, n in names:
          let at = if travelPick == i: big else: place(0, dp(22))
          let r = travelled(at, "gallery-travel-" & n)
          fill(r, if travelPick == i: ui.theme.select else: ui.theme.face2)
          box(r, ui.theme.shadow)
          text(r.x + dp(6), r.y + dp(4), n, if travelPick == i: ui.theme.selectText else: ui.theme.text)
          if travelPick != i and interact(idOf("travel" & n), at, focusable = false).clicked: travelPick = i
        label("Click a row: it flies into the box; another sends it back.", color = ui.theme.gray)
    group "animateChanges and keyframes: the layout's changes glide":
      if button("&Sort them again"): changeRows = changeRows[1 .. ^1] & changeRows[0]
      animateChanges(springSmooth):
        for name in changeRows:
          withId(name):
            let r = place(0, dp(22))
            fill(r, ui.theme.face2)
            box(r, ui.theme.shadow)
            text(r.x + dp(6), r.y + dp(4), name, ui.theme.text)
      let hopY = keyframes([(0, 0.0), (300, -10.0), (600, 0.0), (1400, 0.0)], cvSine)
      let hopLane = place(0, dp(28))
      disc(float(hopLane.x + dp(14)), float(hopLane.y + dp(18)) + hopY, dp(6).float, color(200, 120, 40))
      label("Each row known by its withId slides from where it was; the dot hops on its keyframes.",
            color = ui.theme.gray)
    group "lottie: an animation from a designer's tool":
      if galleryLottie == nil: galleryLottie = loadLottie(GalleryLottie)
      lottie(galleryLottie, 120, 120)
      label("A Lottie file drawn by Canvas 2D: a ring drawn by a trim path, a dot through a mask.",
            color = ui.theme.gray)

var
  # (the Guidelines page: the parts docs/hig.md asks for)
  gBold = csMixed
  gMinutes = 58
  gSize = 12.0
  gCode = ["", "", "", ""]
  gMore = false
  gCase = false
  gSheet = false
  gSheetPage = 0
  gSheetChanged = false
  gTitle = "Annual Report"
  gTitleCopy = ""
  gTipOpen = false
  gTipDone = false
  gSaveAsk = false
  gEditing = false
  gGroceries = @["Milk", "Bread", "Eggs", "Coffee"]
  gQuery = ""
  gScope = 0
  gAddOpen = false
  gNewItem = ""

proc guidelinesTab() =
  ## The parts the interface guidelines ask for (docs/hig.md): Retro Report and Retro Groceries
  ## (examples/higdesk.nim, examples/higphone.nim) use them all.
  adaptive(320):
    group "The desktop's":
      checkbox("&Bold (some of the text is)", gBold)
      helpText "Mixed: part of what is chosen is bold. A click makes all of it bold, another none."
      row([90, -1]):
        label "&Minutes:"
        spin(gMinutes, 0, 59, w = dp(70), wrap = true)
        label "Type si&ze:"
        numberSpin(gSize, 1, 400, sizes = [8.0, 9, 10, 12, 14, 18, 24, 36, 48, 72])
      label "A code in four boxes (each goes on to the next when full):"
      row:
        for i in 0 ..< 4: edit(gCode[i], w = dp(56), maxLen = 4, autoExit = true)
      unfoldButton("&Options", gMore)
      if gMore: checkbox("Match &case", gCase)
      label ellipsizePath("/home/sultan/Documents/Reports/2026/November/annual-report.pdf", dp(260))
      row:
        if button("P&roperties..."):
          gTitleCopy = gTitle
          gSheetChanged = false
          gSheet = true
        if button("&Tip"): gTipOpen = true
        if button("Clo&se..."): gSaveAsk = true
        if button("Wh&at's This?"): startHelpMode()
        helpText "The next click on a control shows what it is for (Shift+F1 too)."
    group "The phone's":
      if navBar("Groceries", action = if gEditing: "Done" else: "Edit", done = gEditing) == npAction:
        gEditing = not gEditing
      searchBar(gQuery)
      let words = withWord(gQuery).toLowerAscii      # (with the word a phone's keyboard still holds)
      scopeBar(["All", "To Buy", "Bought"], gScope)
      var gone = -1
      editTableGroup("Today", gEditing):
        for i, it in gGroceries:
          if words.len > 0 and words notin it.toLowerAscii: continue
          if tableRow(it, accessory = taChevron, key = it).deleted: gone = i
      if gone >= 0: gGroceries.delete(gone)
      let m = tableMoved()
      if m.moved and m.a < gGroceries.len and m.b < gGroceries.len:
        let it = gGroceries[m.a]
        gGroceries.delete(m.a)
        gGroceries.insert(it, m.b)
      tableGroup(""):
        if tableButton("Add Item"):
          gNewItem = ""
          gAddOpen = true
          focusFirstText(inDialog = true)
      row:
        glassButton("Regular")
        glassButton("Prominent", prominent = true)
  let answer = propertySheet(gSheet, gTitle & " Properties", gSheetPage, ["General", "Summary"], 380,
                             gSheetChanged):
    case gSheetPage
    of 0:
      form 70:
        field "&Title:":
          if edit(gTitleCopy): gSheetChanged = true
    else: label "Pages: 12"
  if answer in {saOk, saApply}: gTitle = gTitleCopy
  discard msgBox(gTipOpen, "Gallery", "Hold Shift while you drag for a straight line.", ["OK"], miInfo,
                 gTipDone)
  discard saveChangesBox(gSaveAsk, gTitle)
  if beginModalSheet(gAddOpen, "New Item", done = "Add", doneEnabled = gNewItem.len > 0):
    edit(gNewItem, hint = "Name")
    if endModalSheet(gAddOpen) == shDone: gGroceries.add gNewItem

proc kitTab() =
  tabs kTab, ["F&orms", "Co&de", "&Pages", "&Jobs", "Mo&tion", "&Graph", "Te&rminal", "&Surfaces",
              "Pho&ne", "Gl&ass", "St&yles", "Pi&ctures", "&Bare window", "&Media"]:
    case kTab
    of 0:
      adaptive(300):
        group "A form of a Nim object (formOf)":
          let before = staff
          if formOf(staff, labelW = dp(96)):
            history.record("Typing", staff, before, merge = "staff")
          if button("&Add to the grid", enabled = formValid(staff)):
            let was = staffList
            staffList.add staff
            history.record("Add", staffList, was)
            status = "Added " & staff.name
        group "A grid of a seq of them (gridOf)":
          gridOf(staffList, staffSel, height = 7)
          label("A header's click sorts by it. Edit, Undo (Ctrl+Z) takes the changes and the " &
                "rows added back.", color = ui.theme.gray)
    of 1:
      row:
        label "&Language:"
        combo(["Text", "Nim", "Python", "C", "JSON", "Shell"], codeLang, w = dp(90))
        label "&Find:"
        edit(codeFind, w = dp(120))
      codeEdit(codeText, lines = 14, lang = CodeLang(codeLang), find = codeFind)
      label("Ctrl+/ comments the lines, Tab and Shift+Tab indent them, F3 finds the next.",
            color = ui.theme.gray)
    of 2:
      pageView(nav):
        case nav.page
        of "contacts":
          pageHeader(nav, "Contacts")
          var names: seq[string]
          for c in contacts: names.add c[0]
          listDetail(contactOpen, dp(190)):
            if listbox(names, contactSel, rows = 8): contactOpen = true
          do:
            let c = contacts[contactSel]
            label c[0], bold = true
            label c[1] & ", " & c[2]
            if button("&More about " & c[0].split(' ')[0] & "..."): nav.push("more")
          label("Side by side where there is room, one at a time on a phone (listDetail); " &
                "More opens a page over this one (pageView).", color = ui.theme.gray)
        of "more":
          pageHeader(nav, contacts[contactSel][0])
          label "Works in " & contacts[contactSel][2] & " as a " & contacts[contactSel][1].toLowerAscii & "."
          label("Back, Esc or Alt+Left goes back; the phone's Back too.", color = ui.theme.gray)
    of 4: motionPage()
    of 5: graphPage()
    of 6: terminalPage()
    of 7: surfacesPage()
    of 8: phonePage()
    of 9: glassPage()
    of 10: stylesPage()
    of 11: picturesPage()
    of 12: barePage()
    of 13: mediaPage()
    else:
      adaptive(300):
        group "A job on another thread (retroui/jobs)":
          row:
            label "Primes &below:"
            intEdit(primeTo, w = dp(100), lo = 1000, hi = 50_000_000, thousands = true)
          row:
            if button("&Count", enabled = primeJob == nil or primeJob.ended):
              primeJob = countPrimes(primeTo)
            if button("C&ancel", enabled = primeJob != nil and primeJob.running): primeJob.cancel()
          when not compileOption("threads"):
            # (a web page the browser gave no threads: the work runs on the page's one thread)
            label("This page runs without threads (the browser would not give it them): " &
                  "Count holds the window until it ends.", color = ui.theme.gray)
          if primeJob != nil:
            progress(primeJob.progress)
            label(case primeJob.state
                  of jsDone: $primeJob.value & " primes"
                  of jsCancelled: "Cancelled"
                  of jsFailed: primeJob.error
                  else: "Counting... the window stays awake")
        group "Loaded once, shared (retroui/queries)":
          # (two views of the same entry: one load; Refresh keeps the list shown while it reloads)
          let a = query("gallery:time", slowClock, maxAge = 30_000)
          let b = query("gallery:time", slowClock, maxAge = 30_000)
          if a.loading and not a.has: label "Loading..."
          elif a.failed: label("Could not: " & a.error)
          else:
            label("First view: " & a.value)
            label("Second view: " & b.value & " (the same load)")
          row:
            if button("&Refresh"): invalidate("gallery:")
            if a.loading and a.has: label("Loading again...", color = ui.theme.gray)
        group "animated(value, ms)":
          if button(if wideBar: "&Narrow" else: "&Widen"): wideBar = not wideBar
          let r = place(0, dp(14))
          fill(rect(r.x, r.y, int(r.w.float * animated(if wideBar: 1.0 else: 0.2, 300)), r.h),
               ui.theme.select)
        group "An icon in the tray (retroui/tray)":
          checkbox "Show the gallery's &icon in the tray", trayOn
          if trayOn and not trayIconShown():
            label("No tray on this system", color = ui.theme.gray)

const GallerySrc = staticRead("gallery.nim")   ## (View, Code: each page's code)

proc tabCode(t: int): string =
  ## The code of the gallery's page `t`, from its source: the branch of
  ## `case tab`, or the proc it calls.
  let ls = GallerySrc.splitLines
  proc body(a, b: int): string =
    var least = high(int)
    for l in ls[a ..< b]:
      if l.strip.len > 0: least = min(least, l.len - l.strip(trailing = false).len)
    var e = b
    while e > a and ls[e - 1].strip.len == 0: dec e
    for l in ls[a ..< e]: result.add (if l.len >= least: l[least .. ^1] else: "") & "\n"
  proc procOf(name: string): string =
    for i, l in ls:
      if l.startsWith("proc " & name & "("):
        var j = i + 1
        while j < ls.len and (ls[j].len == 0 or ls[j][0] == ' '): inc j
        return body(i, j)
  let start = ls.find("    case tab")
  if start < 0: return ""
  var i = start + 1
  var fallback = ""
  while i < ls.len and (ls[i].len == 0 or ls[i].startsWith("    ")):
    let head = ls[i].strip
    if ls[i].startsWith("    of ") or ls[i].startsWith("    else"):
      let colon = head.find(':')
      var hit = head.startsWith("else")
      if head.startsWith("of "):
        for n in head[3 ..< colon].split(','):
          if n.strip == $t: hit = true
      if hit:
        let rest = head[colon + 1 .. ^1].strip
        var j = i + 1
        while j < ls.len and (ls[j].len == 0 or ls[j].startsWith("      ")): inc j
        let code = if rest.len > 0: procOf(rest.split('(')[0]) else: body(i + 1, j)
        if head.startsWith("else"): fallback = code
        else: return code
    inc i
  fallback

proc setScheme(i: int) =
  scheme = i
  ui.theme = [Classic, Gray, Dark][i]

const tabNames = ["Controls", "Lists", "Business", "Charts", "Drawing", "Scrolling",
                  "More", "Markdown", "Apps", "Files", "Records", "Windows", "Planning",
                  "Map && 3D", "Canvas", "HTML", "Reports", "System", "Forms && Code", "Guidelines"]

let memLogOn = getEnv("RETRO_MEMLOG") == "1"
var
  memLogAt = 0'i64
  memLogTabs: set[0 .. 31]

proc memLogTick() =
  ## RETRO_MEMLOG=1 (tools/soak.sh): every 20 seconds a line on stderr -- the memory held and the
  ## tabs shown since the line before, so the soak's growth says which tab holds it (0.99.33).
  if not memLogOn: return
  memLogTabs.incl tab
  if ui.now < memLogAt: return
  memLogAt = ui.now + 20_000
  var shown: seq[string]
  for t in memLogTabs: shown.add tabNames[t].replace("&&", "&")
  memLogTabs = {}
  memoryPartsSample()
  var parts: seq[string]
  for (what, bytes) in memoryPartsLast():
    if bytes >= 4 shl 20: parts.add what & " " & $(bytes shr 20) & " MB"
  try:
    stderr.writeLine "memlog: " & $(heapHeld() shr 20) & " MB held; tabs shown: " & shown.join(", ") &
                     "; " & parts.join(", ")
  except IOError: discard

# (`look`: the colors, sizes and font chosen in View, Appearance kept for
# the next start; the frame the user picks is kept by the toolkit itself)
app "Control Gallery", 760, 540, look = "retro-gallery":
  if closeRequested():
    cancelClose()
    showConfirm = true

  menubar:
    menu "&File":
      if menuItem("&New", "Ctrl+N"): status = "New file"
      if menuItem("&Open...", "Ctrl+O"): status = "Open..."
      if menuItem("&Save", "Ctrl+S"): status = "Saved " & name
      menuSeparator()
      if menuItem("E&xit", "Alt+F4"): showConfirm = true
    menu "&Edit":
      undoMenuItems(history)
      menuSeparator()
      if menuItem("Cu&t", "Ctrl+X"): status = "Cut"
      if menuItem("&Copy", "Ctrl+C"): status = "Copy"
      if menuItem("&Paste", "Ctrl+V"): status = "Paste"
    menu "&View":
      if menuItem("&Classic colors", checked = scheme == 0): setScheme(0)
      if menuItem("&Gray dialogs", checked = scheme == 1): setScheme(1)
      if menuItem("&Dark", checked = scheme == 2): setScheme(2)
      menuSeparator()
      if menuItem("Show g&rid", checked = showGrid): showGrid = not showGrid
      submenu "&Toolbar Labels":
        for lk in [blIconOnly, blTextBelow, blTextBeside, blTextOnly]:
          if menuItem($lk, checked = toolbarLook == lk): setToolbarLook(lk)
      menuSeparator()
      if menuItem("This Page's &Code...", "Ctrl+U"): showCode = true
      if menuItem("&Appearance..."): showLook = true
    menu "&Insert":
      if menuItem("&Date and Time"): status = "Inserted " & $today()
      if menuItem("&Page Break", "Ctrl+Enter"): status = "Page break"
      menuSeparator()
      # (a long submenu: on a short screen it moves up to fit, or goes on in
      # columns; the pointer on its way to it leaves it open)
      submenu "&Field":
        for f in ["Author", "Title", "Subject", "Company", "Address", "City", "Country", "Phone",
                  "Email", "Website", "Date", "Time", "Page Number", "Page Count", "File Name",
                  "File Size", "Created", "Modified", "Printed", "Version", "Invoice Number",
                  "Customer", "Amount", "Tax", "Total", "Due Date", "Signature", "Barcode"]:
          if menuItem(f): status = "Inserted the field " & f
    if tab == 18 and kTab == 6 and term != nil:
      # (the Terminal page shown: a menu of its own -- the terminal's items, in an app's menu)
      menu "&Terminal":
        terminalEditItems(term)
        menuSeparator()
        if menuItem("&Find...", "Ctrl+Shift+F"): termFindOpen = true
        menuSeparator()
        terminalViewItems(term)
        menuSeparator()
        terminalItems(term)
    menu "&Window":
      # (Cascade, Tile, Always on Top for the active window, the windows)
      mdiWindowMenu("gallery")
    menu "&Help":
      if menuItem("&About Gallery..."): showAbout = true

  toolbar:
    if barButton(pxNew, "New"): status = "New file"
    if barButton(pxOpen, "Open"): status = "Open..."
    if barButton(pxSave, "Save"): status = "Saved " & name
    toolSeparator()
    if barButton(pxCut, "Cut"): status = "Cut"
    if barButton(pxCopy, "Copy"): status = "Copy"
    if barButton(pxPaste, "Paste"): status = "Paste"
    toolSeparator()
    if toolButton("B", "Bold", down = boldOn, bold = true): boldOn = not boldOn
    if toolButton("I", "Italic", down = italicOn): italicOn = not italicOn
    toolSeparator()
    if toolButton(pxPrint, "Print"): status = "Printing..."
    if toolButton(pxHelp, "About"): showAbout = true

  statusbar(status, languages[lang], if boldOn: "BOLD" else: "    ")
  if phoneBars:
    # a phone app's bottom navigation and floating button
    if bottomNav([(pxHome, "Home"), (pxSearch, "Search"), (pxBell, "Alerts"),
                  (pxUser, "Profile")], navSel):
      status = "Went to " & ["Home", "Search", "Alerts", "Profile"][navSel]
    if fab(nfPlus, "New item"): toast("New item", glyph = nfPlus)

  # (the tabs: Ctrl+Tab and Ctrl+Shift+Tab, or the arrows on the strip --
  # twenty of them would take most letters, and Alt + a letter is the
  # menus' (F, E, V, I, W, H) and the controls' of each page)
  memLogTick()
  tabs(tab, tabNames):
    case tab
    of 19: guidelinesTab()
    of 18: kitTab()
    of 14: canvasTab()
    of 15: htmlTab()
    of 16: reportsTab()
    of 17: systemTab()
    of 10: recordsTab()
    of 11: windowsTab()
    of 12: planningTab()
    of 13: mapTab()
    of 0:
      adaptive(280):
        group "Buttons":
          row:
            if button("OK", isDefault = true): status = "OK clicked"
            if button("Cancel"): status = "Cancel clicked"
          tooltip "Cancel does nothing here"
          row:
            discard button("Disabled", enabled = false)
            if button("&Delete..."): showDelete = true
          row:
            if button("R&un", w = dp(72)): running = not running
            if button("Reset", w = dp(72)):
              progress = 0.0
              running = false
          # (a picture and a label: four looks)
          row:
            if button("Save", pxSave, blIconOnly): status = "Save (icon only)"
            if button("Print", pxPrint, blTextOnly): status = "Print (text only)"
          row:
            if button("Open", pxOpen, blTextBelow): status = "Open (text below)"
            if button("Find", pxSearch, blTextBeside): status = "Find (text beside)"
        group "Choices":
          checkbox "&Auto save", autoSave
          checkbox "Keep &backups", backups
          checkbox "Show grid", showGrid
          checkbox "Disabled", backups, enabled = false
          separator()
          radio "&Small", size, 0
          radio "&Medium", size, 1
          radio "&Large", size, 2
        group "Text":
          label "&Name:"
          edit name
          label "&Password:"
          edit secret, password = true
          row([60, 70]):
            label "Copies:"
            spin copies, 1, 99, w = 70
      adaptive(420):
        group "Values":
          row([60, -1]):
            label "Volume:"
            slider volume, 0, 100
            label "Zoom:"
            slider zoomLevel, 1, 5, ticks = 4
            label "Scroll:"
            hscroll scrollPos, 0, 100, page = 10
          row([60, -1]):
            label "Saving:"
            progress(progress)
        group "Pickers":
          row([70, -1]):
            label "Lan&guage:"
            combo languages, lang
            label "Colors:"
            if combo(["Classic", "Gray dialogs", "Dark"], scheme):
              setScheme(scheme)
          label keptText((volume, zoomLevel, copies), "Volume " & $volume & "%, zoom " & $zoomLevel & "x, " &
                $copies & " copies")
    of 1:
      adaptive(420):
        group "Fi&les":
          listbox files, fileSel, rows = 13, tabs = [110, 160]
          contextMenu:
            if menuItem("&Open"): status = "Open " & files[fileSel]
            if menuItem("&Rename..."): status = "Rename"
            menuSeparator()
            if menuItem("&Delete"): showDelete = true
          if doubleClicked(): status = "Opened " & files[fileSel]
          label "Right-click a file for its menu."
        group "&Notes":
          editArea notes, lines = 13
    of 2:
      adaptive(380):
        group "&Orders: sort by a header, F2 edits a total":
          let ev = grid(orderCols, orders, orderSel, height = 8,
                        sortColumn = orderSort.col, sortDescending = orderSort.desc)
          if ev.sorted:
            orderSort = (ev.sortColumn, ev.sortDescending)
            sortRows(orders, ev.sortColumn, ev.sortDescending)
          if ev.edited:
            var v: float
            if parseNumber(ev.text, v): orders[ev.row][3] = formatNumber(v)
          if ev.activated: status = "Order " & orders[orderSel][0]
        group "&Tree":
          tree(treeSel, 8):
            branch "Company", open1:
              branch "Sales", open2:
                leaf "Invoices"
                leaf "Quotes"
              branch "Stock", open3:
                leaf "Items"
                leaf "Suppliers"
              leaf "Reports"
          if doubleClicked(): status = "Opened " & treeSel
      adaptive(420):
        group "For&m":
          form 70:
            field "Due date:": datePicker due
            field "Amount:": numberEdit amount
            field "Quantity:": intEdit qty, lo = 0
            field "City:": comboEdit city, cities
            field "Help:":
              if link("Open nim-lang.org"): openUrl("https://nim-lang.org")
        group "Contact &by":
          checkList channels, channelOn, rows = 6
    of 3:
      row:
        label "&Kind:"
        combo(chartKindNames, chKind)
        label chEvent, color = ui.theme.gray
      let e = chart(chartKindNames[ChartKind(chKind)], ChartKind(chKind), chMonths,
                    [series("2025", [12.0, 15, 14, 18, 21, 25]),
                     series("2026", [14.0, 17, 19, 22, 20, 28])],
                    height = dp(240), opts = ChartOpts(palette: @businessColors, target: 25,
                    format: NumFormat(prefix: "$", suffix: "K")))
      if e.clicked: chEvent = "Clicked " & chMonths[e.index mod chMonths.len]
      adaptive(220):
        card("Cash flow"):
          chart("", chWaterfall, ["Start", "Sales", "Rent", "Salaries", "Tax"],
                [series("", [120.0, 80, -30, -90, -25])], height = dp(190),
                opts = ChartOpts(totalAt: @[0], dataLabels: true))
        card("Pipeline"):
          chart("", chFunnel, ["Leads", "Qualified", "Proposals", "Won"],
                [series("", [1200.0, 640, 310, 75])], height = dp(190))
        card("Target"):
          gauge("Sales vs target", 78, hi = 100, target = 90,
                format = NumFormat(suffix: "%"), height = dp(190))
        card("Share"):
          chart("", chDonut, ["North", "South", "East", "West"],
                [series("Sales", [42.0, 28, 18, 12])], height = dp(190),
                opts = ChartOpts(palette: @businessColors))
    of 4:
      adaptive(420):
        group "Canvas":
          # (sizes through `dp`: the drawing grows with the UI's scale)
          let r = canvas(0, dp(200))
          # (what a screen reader says of the drawing: canvas() draws no text of its own)
          accessNode(arImage, "A drawing of bars and text", id = 0, r = r)
          fill(r, ui.theme.field)
          box(r, ui.theme.frame)
          if showGrid:
            for x in countup(r.x + dp(10), r.x + r.w - 2, max(2, dp(10))):
              vline(x, r.y + 1, r.h - 2, ui.theme.face)
            for y in countup(r.y + dp(10), r.y + r.h - 2, max(2, dp(10))):
              hline(r.x + 1, y, r.w - 2, ui.theme.face)
          for i in 0 ..< 8:
            let w = dp(20 + i * 12)
            fill(r.x + dp(16 + i * 4), r.y + dp(16 + i * 20), w, dp(14), palette[i + 8])
          let tx = max(r.x + dp(150), r.x + r.w - textWidth("fill, box, lines,") - dp(24))
          var ty = r.y + dp(20)
          for (t, bold) in [("Draw anything:", false), ("fill, box, lines,", false),
                            ("text and icons.", true)]:
            text(tx, ty, t, ui.theme.fieldText, bold)
            ty += lineHeight()
          text(tx, ty + dp(4), "Big", palette[colorSel], true, 3)
        group "Palette":
          for i, c in palette:
            if i mod 4 == 0: beginRow()
            let r = canvas(dp(32), if fingers(): dp(30) else: dp(24))   # (a finger's height)
            accessNode(arButton, "Color " & $(i + 1), id = 0, r = r,
                       states = if i == colorSel: {asSelected} else: {})
            fill(r, c)
            box(r, ui.theme.frame)
            if i == colorSel: box(inset(r, 2), if i == 0: palette[15] else: palette[0])
            if mouseIn(r) and ui.pressed: colorSel = i
            if i mod 4 == 3: endRow()
          row:
            for g in [pxNew, pxOpen, pxSave, pxCut, pxCopy, pxPaste]:
              icon(g, ui.theme.text, 1.0)

    of 6:
      adaptive(260):
        card("More controls"):
          label "Price range:"
          rangeSlider(priceLo, priceHi, 0, 500)
          label("$" & $priceLo & " to $" & $priceHi, color = ui.theme.gray)
          row:
            let pick = menuButton("E&xport", ["PNG", "JPEG", "-", "PDF"])
            if pick >= 0: status = "Export as " & ["PNG", "JPEG", "", "PDF"][pick]
            let sb = splitButton("&Save", ["Save As...", "Save a Copy..."])
            if sb.clicked: status = "Saved"
            if sb.chose >= 0: status = ["Save As", "Save a Copy"][sb.chose]
          row:
            label "Color:"
            if colorWell(wellColor, "gallery", title = "Pick a color"): status = "Color " & hexOf(wellColor)
          tagInput(tagList, tagText)
          accessName "City"
          autocomplete(acCity, ["Muscat", "Muttrah", "Sohar", "Salalah", "Nizwa", "Sur", "Ibri", "Barka"])
          row:
            knob(volumeKnob, 0, 100, label = "Vol")
            col:
              led(true, "Online")
              led(false, "Syncing", color(255, 160, 0))
              pill("Paid", color(0, 140, 0))
          for i, t in ["General", "Advanced"]:
            if accordionHeader(t, i, openSection):
              label(if i == 0: "Shown when General is open" else: "Advanced settings here")
          timeline([("09:00", "Order placed", "Al Noor Trading"), ("11:30", "Packed", ""),
                    ("14:10", "Shipped", "by courier")], current = 1)
        card("Switches"):
          toggle("Wi-Fi", wifi)
          toggle("&Bluetooth", bluetooth)
          segmented(["Day", "Week", "Month"], period)
          rating(stars)
        card("Search and tags"):
          searchBox(query, "Search files")
          let ev = chips(tags, tagOn, closable = true)
          if ev.clicked >= 0: tagOn[ev.clicked] = not tagOn[ev.clicked]
          if ev.closed >= 0:
            tags.delete(ev.closed)
            tagOn.delete(ev.closed)
          row:
            badge($tags.len)
            badge("NEW", color(0, 128, 0))
            spinner()
        card("Icons (Nerd Fonts)"):
          row:
            for g in [nfFolder, nfFileImage, nfMusic, nfCog, nfStar, nfHeart,
                      nfGithub, nfAndroid, nfTerminal]:
              icon(g, ui.theme.select, 1.5)
          iconLabel(nfFolderOpen, "Documents", iconColor = color(222, 170, 40))
        card("Pixel icons (1990s)"):
          var k = 0
          while k < pixelIconNames.len:
            row:
              for j in 0 ..< 8:
                if k + j < pixelIconNames.len:
                  label pixelIconChar(k + j)
                  tooltip "px" & pixelIconNames[k + j]
            k += 8
          row:
            for g in [pxFolder, pxComputer, pxTrashFull, pxWarning]:
              icon(g, ui.theme.text, 2.0)
          iconLabel(pxDocuments, "Documents")
          if button(pxBell & " Show a balloon"):
            toast("Saved \"Untitled project\" to Documents.", glyph = pxCheck,
                  title = "Control Gallery")
        card("Text"):
          heading("Heading", 2)
          styledText("Italic, underlined", style(italic = true, underline = true))
          styledText("Mono 0O1lI", style(mono = true))
          label "العربية: مرحبا بالعالم"
          label "ภาษาไทย: สวัสดีครับ"
          label "Tiếng Việt: Xin chào thế giới"
          label "Size: " & $uiScale() & "% (Ctrl + / - / 0)"
          row:
            if button("Smaller"): setUiScale(scaleStep(-1))
            if button("Larger"): setUiScale(scaleStep(1))
        card("Color and time"):
          colorPicker(pickColor)
          timePicker(hour, minute)
        card("More"):
          expander("Advanced", advancedOpen):
            checkbox("Expert mode", expert)
            paragraph "Expanders fold away what most people do not need."
    of 8:
      adaptive(300):
        card("Settings rows"):
          settingToggle("&Notifications", notify, "Alerts for new messages")
          settingChoice("Sync", ["Hourly", "Daily", "Never"], syncEvery)
          settingSlider("Brightness", brightness, 0, 100, suffix = "%")
          settingToggle("Phone &bars", phoneBars, "A bottom navigation bar and a floating button")
          if settingLink("Look", "Colors, sizes and the font"): lookOpen = not lookOpen
          if lookOpen: appearanceSettings()
        card("People, steps, pages"):
          row:
            for n in ["Sultan Al-Said", "Maryam Al Balushi", "Omar", "Layla Haddad"]:
              if avatar(n): status = n
          let back = stepper(["Cart", "Address", "Payment", "Done"], step)
          if back >= 0: step = back
          row:
            if button("Back", enabled = step > 0): dec step
            if button("Next", enabled = step < 3): inc step
          if pager(page, 20): status = "Page " & $(page + 1)
        card("Banners"):
          if bannerShown:
            case banner("A new version is ready.", bkInfo, ["Update"])
            of 0: bannerShown = false
            of 1: status = "Updating..."
            else: discard
          discard banner("Low on storage: 300 MB left.", bkWarning, closable = false)
          row:
            if not bannerShown and button("Show the banner again"): bannerShown = true
            if button(pxBell & " Notify"):
              toast("You have 3 new messages from Maryam and Omar.", glyph = pxBell,
                    title = "Retro Mail")
        card("Numbers"):
          rowPx([-1, FontH * 3]):
            col:
              label "Sales", color = ui.theme.gray
              heading(formatNumber(sales[^1] * 1000, 0), 2)
              sparkline(sales, w = dp(120))
            progressRing(progress)
          factList([("Orders", $orders.len), ("Best month", "May"),
                    ("Customers", "Al Noor Trading, Gulf Print House, Sohar Steel")])
        card("Files"):
          row:
            if sandbox.len == 0: makeSandbox()
            pictureBox(sandbox.parentDir / "sample.png", w = dp(72), h = dp(72))
            col:
              if button("&Open a file..."): pickOpen = true
              label(if picked.len > 0: picked.extractFilename else: "Nothing picked yet",
                    color = ui.theme.gray)
          emptyState(pxInbox, "No messages", h = dp(110), detail = "New ones show up here.")
    of 9:
      filesTab()
    of 7:
      let ev = markdownView(mdText)
      if ev.task >= 0: toggleTask(mdText, ev.task)
      if ev.link.len > 0: discard openLink(ev.link)
    else:
      label "A scroll panel: use the wheel, the scroll bar or Tab through it."
      scrollPanel -1:
        for i in 0 ..< settings.len:
          row([30, 130, -1]):
            label $(i + 1)
            checkbox "Enabled", settings[i].on
            accessName "Setting " & $(i + 1)
            edit settings[i].name

  undoKeys(history)
  if hotkeyPressed("Ctrl+U"): showCode = true
  if trayOn:
    let t = trayIcon(GalleryIconPng, "Control Gallery: " & status, ["&Show the Gallery", "-", "E&xit"])
    if t.clicked or t.picked == 0: status = "The tray icon was clicked"
    if t.picked == 2: showConfirm = true

  # (View, This Page's Code: how the page shown is made, from the gallery's source)
  var shownCode {.global.}: string
  if showCode and shownCode.len == 0: shownCode = tabCode(tab)
  dialog(showCode, "Code", 640):
    codeEdit(shownCode, lines = 18, readOnly = true)
    row:
      spring()
      if button("&Copy"):
        putClipboardText(shownCode)
        status = "The code is on the clipboard"
      if button("Close", isDefault = true): showCode = false
  if not showCode: shownCode = ""

  filesJob()
  if focusM != nil:
    if not quickOn and tab == 9 and filesMode == 0 and quickLookKey(): quickOn = true
    let ql = quickLook(focusM, quickOn)
    if ql.open: discard openFile(ql.item.path)
    if ql.properties:
      quickOn = false
      galleryPropsItems = @[ql.item]
      galleryProps = true
  propertiesDialog(galleryProps, galleryPropsItems)
  if filePicker(pickOpen, picked, patterns = ["*.png", "*.jpg", "*.md", "*.nim"]):
    status = "Picked " & picked

  if running:
    progress += 0.01
    if progress >= 1.0:
      progress = 1.0
      running = false
      status = "Done"
    wakeIn(40)

  # (colors, sizes -- touch or desktop controls --, text and font: kept by `look`)
  dialog(showLook, "Appearance", 420):
    appearanceSettings()
    row:
      spring()
      if button("Close", isDefault = true): showLook = false

  aboutBox(showAbout, "Control Gallery", RetroVersion,
           ["Every control of Retro Nim UI, page by page: Windows 3.1 widgets " &
            "for Nim on Windows, macOS, Linux, Android and iOS."],
           tagline = "Every control of Retro Nim UI",
           iconPng = GalleryIconPng, glyph = pxApp,
           whatsNew = ["Files: Quick Look and Properties for what is chosen, groups that fold, colour tags " &
                       "put on it; the Sage colour scheme (View > Appearance); the dial, the bar of " &
                       "classes and the tag drawn for the Glass look; Pictures no longer stops the app",
                       "System: the hardware (torch, brightness, volume, NFC, Bluetooth, sensors), the " &
                       "desktop's shell (file types, recent files, the icon's menu), your contacts, " &
                       "calendar and photos; Pictures: a round picture turning, a marquee; the Glass " &
                       "look's trees, grids and bars in glass, its white made white, a phone's menus; " &
                       "three new colour schemes: Cheddar, Twilight and Tangerine (View > Appearance)",
                       "Forms & Code > Phone: a navigation bar, picker wheels, a number with - and +, " &
                       "page dots, rows with actions behind them, an action sheet, a bottom sheet, a " &
                       "popover; one more look, Gloss (View > Appearance)",
                       "Forms & Code > Terminal: kitty's keys and pictures for the programs that ask, a " &
                       "Terminal menu in the menu bar, a find bar (Ctrl+Shift+F), a picture shown in it; " &
                       "the Glass look lit from above, its fields, tabs, groups and menus rounded",
                       "Forms & Code > Terminal: your shell in a box, its colors, scrolling back, copy " &
                       "and paste; > Surfaces: frosted glass, shadows, a picture in a circle; > Jobs: a " &
                       "load shared by two views; > Motion: timed steps, a box that flies across",
                       "Forms & Code > Motion: springs, a note in and out, rows gliding, a square thrown " &
                       "to a point, a simulation; > Graph: a topic map and a mind map that lay themselves out",
                       "Forms and grids from your types, Undo, pages, jobs on worker threads, a code " &
                       "editor, translations with plurals, the tray; View, This Page's Code (Ctrl+U)",
                       "Retro Podcast: a podcast player for every system and the web, built from them",
                       "Nine more color schemes: High Contrast and High Contrast White, Midnight, " &
                       "Emerald, Rose, Slate, Mahogany, Amber, Green Screen; 7GUIs as an app",
                       "Retro Navigator 0.4.0: the page's look on the tool bar, the window's own " &
                       "scroll bars on pages (webScrollBars), white Classic pages, a zoom slider",
                       "Retro Navigator 0.3.0: ads blocked by the engine, pages in 1995's look, " &
                       "video full screen, screenshots marked up; webBind: typed calls from pages",
                       "Pictures on the clipboard, shortcuts of the whole desktop, metered networks, " &
                       "the system's settings followed; retrokit linux: .deb, .rpm, install.sh",
                       "Retro DNS, a DNS changer for phones and computers; retroapk --java " &
                       "for an app's own Java; retroui/admin, a command as the administrator",
                       "Retro Navigator gets tabs, keeps ads and trackers off the pages, takes " &
                       "links to secure addresses and loads them ahead; webStartScript, webClearData",
                       "Retro Navigator: a web browser of 1995 around the system's engine; " &
                       "snap layouts over the maximize button on Windows 11",
                       "Title bars with Windows 95's buttons: minimize, maximize and close on every " &
                       "window and dialog; Windows 3.1's two are a setting away (Appearance)",
                       "Scrolling inside scrolling: a list in a panel passes a swipe on at its ends, " &
                       "as on Android; the wheel too",
                       "Memory: charts with areas, treemaps, the screen reader's names, smooth lines no " &
                       "longer keep a copy each frame; Files: Up twice goes up two",
                       "The keyboard: a tool bar one stop of Tab (the arrows along it), F6 from part to " &
                       "part of the window, tabIndex; every letter underlined once where one Alt reaches it",
                       "HTML: grids by named areas and lines, positioned boxes; Files: Paste Shortcut",
                       "Every app opens quicker: the fonts and icons unpacked while the window opens",
                       "Thai and Vietnamese in every font; flexible boxes and grids in HTML",
                       "Every control reached by Tab alone and named for screen readers: the price " &
                       "range's two ends are two stops, the time's hours and minutes, the stars named",
                       "Files: the List view -- small icons in columns, scrolled sideways",
                       "3D: the models' soft shadows on the ground",
                       "An open drop-down's items read by screen readers; a control they ask to see is " &
                       "scrolled to in every view"],
           credits = [RetroFontCredit,
                      "Map: Natural Earth (public domain)."])

  case msgBox(showConfirm, "Gallery", "Quit the control gallery?",
              ["&Yes", "&No"], miQuestion)
  of 1: quitApp()
  else: discard

  # (made once for the file it names -- built each frame, the box closed or not, it made it anew)
  case msgBox(showDelete, "Delete", keptText(files[fileSel], "Delete " & files[fileSel].split('\t')[0] &
              "?\nThis cannot be undone."), ["&Delete", "Cancel"], miStop)
  of 1: status = "Deleted"
  of 2: status = "Kept"
  else: discard
