# (included by photo.nim) 5.22's layout additions: Layout > Calendar (a book of a year's months,
# Gregorian or Hijri, in English or Arabic: retroui/calendarmaker), Layout > Citations (sources,
# citations in the text, the bibliography: retroui/citations) and a book exported as a flipbook (a
# web page whose pages turn: retroui/flipbook).

const calendarPages = [("A4 Portrait", 210.0, 297.0), ("A4 Landscape", 297.0, 210.0), ("A3 Portrait", 297.0, 420.0),
                       ("Letter Portrait", 215.9, 279.4), ("Square 30 cm", 300.0, 300.0)]

var
  calDlg: tuple[open: bool; year, system, lang, first, page: int; other, photo, cover, lines: bool] =
    (false, 2027, 0, 0, 0, 0, true, true, true, true)
  citeDlg: tuple[open: bool; sel, style: int; page: string; editing: bool; edit: BibSource; pick: bool;
                 path: string] = (false, 0, 0, "", false, BibSource(), false, "")
  sources: seq[BibSource]
  sourcesLoaded = false
  flipDlg: tuple[pick: bool; path: string] = (false, "")

proc sourcesFile(): string = dataDir(AppData) / "Sources.json"

proc loadSources() =
  if sourcesLoaded: return
  sourcesLoaded = true
  try:
    if fileExists(sourcesFile()):
      for j in parseJson(readFile(sourcesFile())).getElems: sources.add sourceOf(j)
  except CatchableError: discard

proc saveSources() =
  var a = newJArray()
  for s in sources: a.add s.toJson
  try:
    createDir(sourcesFile().parentDir)
    writeWhole(sourcesFile(), $a)
  except CatchableError: status = tr("Could not keep the sources")

# ---- Calendar -------------------------------------------------------------------------------------------

proc startCalendar() =
  let now = now()
  if calDlg.system == 1:
    calDlg.year = toHijri(now.year, ord(now.month), now.monthday).year + 1
  else:
    calDlg.year = now.year + 1
  calDlg.open = true

var calJob: tuple[on: bool; b: Book; next, cover, year: int; o: CalendarOptions; today: (int, int, int);
                  arabic: bool; name: string]
  ## (a calendar being made: a page a frame, the window answering meanwhile)

proc makeCalendar() =
  ## (the book made, its pages filled a frame at a time by `calendarJob`)
  let (pname, mmW, mmH) = calendarPages[clamp(calDlg.page, 0, calendarPages.high)]
  discard pname
  let arabic = calDlg.lang == 1
  var st = bookSetup(mmW, mmH, dpi = 150, facing = false, marginMm = 12)
  if arabic: st.binding = bindRight
  let pages = 12 + (if calDlg.cover: 1 else: 0)
  let o = CalendarOptions(system: CalendarSystem(calDlg.system), arabic: arabic,
                          firstDay: [dSun, dMon, dSat][clamp(calDlg.first, 0, 2)], showOther: calDlg.other)
  let name = (if calDlg.system == 1: tr("Hijri Calendar ") else: tr("Calendar ")) &
             (if arabic: hijri.arabicDigits($calDlg.year) else: $calDlg.year)
  let n = now()
  calJob = (true, newBook(st, pages, name), 0, (if calDlg.cover: 1 else: 0), calDlg.year, o,
            (n.year, ord(n.month), int(n.monthday)), arabic, name)

proc calendarJob() =
  ## (the calendar being made: its next page)
  if not calJob.on: return
  let b = calJob.b
  let i = calJob.next
  let arabic = calJob.arabic
  if i < b.pages.len:
    let d = b.doc(i)
    let r = b.marginBox(i)
    if i < calJob.cover:
      var sd = ShapeData(fill: solidPaint(0xFFD6D3CC'u32), stroke: solidPaint(0xFFB8B4AA'u32), strokeWidth: 1,
                         kind: "Rectangle")
      sd.path = rectPath(r.x.float, r.y.float, (r.x + r.w).float, r.y.float + r.h.float * 0.78)
      discard d.addShapeLayer(sd, "Frame 1")
      let hj = calJob.o.system == calHijri
      var t = newText(if arabic: hijri.arabicDigits($calJob.year) & (if hj: " هـ" else: "")
                      else: $calJob.year & (if hj: " AH" else: ""))
      t.spans[0].style.size = float32(r.w) / 6
      t.spans[0].style.color = 0xFF9B2335'u32
      t.spans[0].style.style = "Bold"
      t.x = r.x.float32
      t.y = float32(r.y.float + r.h.float * 0.8)
      t.boxW = r.w.float32
      t.boxH = float32(r.h.float * 0.2)
      t.para.align = textCenter
      discard d.addTextLayer(t)
    else:
      let m = i - calJob.cover + 1
      discard d.addCalendarPage(calendarMonth(calJob.year, m, calJob.o, calJob.today), r,
                                CalendarLook(photo: calDlg.photo, lines: calDlg.lines), arabic)
    b.park([])
    calJob.next = i + 1
    status = calJob.name & ": " & tr("page ") & $(i + 1) & tr(" of ") & $b.pages.len
    wakeIn(1)
    return
  calJob.on = false
  addBook(b)
  status = calJob.name & ": " & $b.pages.len & tr(" pages; Layer > Place Into... puts a photo into a frame")

proc calendarDialog() =
  if not calDlg.open: return
  var go = false
  dialog(calDlg.open, "Calendar", 440):
    paragraph("A book of a year's months to print: each month's days in a grid -- the other calendar's dates " &
              "small beside them --, a frame for a photo above it; every part stays editable.",
              color = ui.theme.gray)
    row([150, -1]):
      label "Calendar:"
      let was = calDlg.system
      if combo(["Gregorian", "Hijri"], calDlg.system, w = dp(160)) and was != calDlg.system:
        let n = now()
        calDlg.year = if calDlg.system == 1: toHijri(n.year, ord(n.month), n.monthday).year + 1 else: n.year + 1
    row([150, -1]):
      label "Year:"
      intEdit(calDlg.year, w = dp(80), lo = (if calDlg.system == 1: 1300 else: 1900),
              hi = (if calDlg.system == 1: 1600 else: 2200))
    row([150, -1]):
      label "Language:"
      combo(["English", "Arabic"], calDlg.lang, w = dp(160))
    row([150, -1]):
      label "Week starts on:"
      combo(["Sunday", "Monday", "Saturday"], calDlg.first, w = dp(160))
    row([150, -1]):
      label "Page:"
      var names: seq[string]
      for (n, _, _) in calendarPages: names.add n
      combo(names, calDlg.page, w = dp(160))
    checkbox("The other calendar's dates", calDlg.other)
    checkbox("A frame for a photo on each month", calDlg.photo)
    checkbox("A cover", calDlg.cover)
    checkbox("The grid's lines", calDlg.lines)
    row:
      spring()
      if button("Create", isDefault = true, w = dp(86)): go = true
      if button("Cancel", w = dp(86)): calDlg.open = false
  if go and not calJob.on:
    calDlg.open = false
    makeCalendar()

# ---- Citations -------------------------------------------------------------------------------------------

proc sourceLine(s: BibSource): string =
  (if s.authors.len > 0: s.authors[0].split(',')[0] & (if s.authors.len > 1: " et al." else: "") else: tr("(no author)")) &
    " " & (if s.year.len > 0: s.year else: "n.d.") & " — " & s.title

proc insertBibliography() =
  let d = cur()
  if d == nil: return
  let style = CiteStyle(citeDlg.style)
  var t = TextData(antialias: true)
  var head = defaultStyle()
  head.size = 22
  head.style = "Bold"
  t.spans.add TextSpan(text: tr(bibliographyTitle(style)) & "\n", style: head)
  var body = defaultStyle()
  body.size = 14
  var it = body
  it.style = "Italic"
  for k, e in bibliography(sources, style):
    for p in e: t.spans.add TextSpan(text: p.text, style: if p.italic: it else: body)
    if k < sources.high: t.spans.add TextSpan(text: "\n", style: body)
  let r = if d.hasSelection: d.clip(d.selBounds) else: rect(d.w div 10, d.h div 10, d.w * 8 div 10, d.h * 8 div 10)
  t.x = r.x.float32
  t.y = r.y.float32
  t.boxW = r.w.float32
  t.boxH = r.h.float32
  t.para.spaceAfter = 8
  d.beginStep("Bibliography")
  d.touchLayers()
  discard d.addTextLayer(t)
  d.endStep()

proc citationsDialog() =
  if not citeDlg.open: return
  loadSources()
  var save = false
  dialog(citeDlg.open, "Citations", 640):
    paragraph("The works you cite: import them (BibTeX .bib, RIS .ris) or add them; cite one where you are " &
              "typing; put the bibliography in a text frame, in the style asked for.", color = ui.theme.gray)
    row:
      label "Style:"
      var names: seq[string]
      for s in CiteStyle: names.add $s
      combo(names, citeDlg.style, w = dp(120))
      label "Page:"
      pushId("citepage")
      edit(citeDlg.page, w = dp(60))
      popId()
    var items: seq[string]
    for s in sources: items.add sourceLine(s)
    citeDlg.sel = clamp(citeDlg.sel, 0, max(0, items.high))
    if items.len == 0: label("No sources yet.", color = ui.theme.gray)
    else: listbox(items, citeDlg.sel, rows = 8, w = dp(600))
    let has = citeDlg.sel in 0 .. sources.high
    if has:
      label(tr("In the text: ") & citeText(sources[citeDlg.sel], CiteStyle(citeDlg.style), citeDlg.sel + 1,
                                            citeDlg.page), color = ui.theme.gray)
    row:
      if button("Insert Citation", w = dp(130), enabled = has):
        if te.on: insertTyped(citeText(sources[citeDlg.sel], CiteStyle(citeDlg.style), citeDlg.sel + 1, citeDlg.page))
        else: status = tr("Click into the text where the citation goes (the Type tool), then Insert Citation")
      if button("Insert Bibliography", w = dp(150), enabled = sources.len > 0 and cur() != nil):
        insertBibliography()
    row:
      if button("Import...", w = dp(96)):
        proc go() =
          if citeDlg.path.len == 0: citeDlg.path = picturesDir()
          citeDlg.pick = true
        if storageFor(go): go()
      if button("Add...", w = dp(80)):
        citeDlg.edit = BibSource(kind: skBook)
        citeDlg.editing = true
      if button("Edit...", w = dp(80), enabled = has):
        citeDlg.edit = sources[citeDlg.sel]
        citeDlg.editing = true
      if button("Remove", w = dp(86), enabled = has):
        sources.delete(citeDlg.sel)
        save = true
      spring()
      if button("Close", isDefault = true, w = dp(86)): citeDlg.open = false
  if citeDlg.editing:
    var done = false
    var ok = false
    dialog(citeDlg.editing, "Source", 460):
      var e = citeDlg.edit
      row([120, -1]):
        label "Kind:"
        var k = ord(e.kind)
        var kinds: seq[string]
        for s in BibKind: kinds.add $s
        if combo(kinds, k, w = dp(160)): e.kind = BibKind(k)
      var authors = e.authors.join("; ")
      for (lab, fld) in [("Authors:", addr authors), ("Title:", addr e.title), ("Journal or Book:", addr e.container),
                         ("Publisher:", addr e.publisher), ("Place:", addr e.place), ("Year:", addr e.year),
                         ("Volume:", addr e.volume), ("Issue:", addr e.issue), ("Pages:", addr e.pages),
                         ("Link:", addr e.url), ("DOI:", addr e.doi)]:
        row([120, -1]):
          label lab
          pushId("src" & lab)
          edit(fld[], w = dp(300))
          popId()
      label("Authors as \"Last, First\", a semicolon between them.", color = ui.theme.gray)
      e.authors.setLen(0)
      for a in authors.split(';'):
        if a.strip.len > 0: e.authors.add a.strip
      if e.key.len == 0 and e.authors.len > 0: e.key = e.authors[0].split(',')[0].strip & e.year
      citeDlg.edit = e
      row:
        spring()
        if button("OK", isDefault = true, w = dp(86)): ok = true
        if button("Cancel", w = dp(86)): done = true
    if ok:
      var found = false
      for s in sources.mitems:
        if s.key == citeDlg.edit.key and s.title == citeDlg.edit.title:
          s = citeDlg.edit
          found = true
      if not found:
        if citeDlg.sel in 0 .. sources.high and sources[citeDlg.sel].key == citeDlg.edit.key:
          sources[citeDlg.sel] = citeDlg.edit
        else: sources.add citeDlg.edit
      save = true
      citeDlg.editing = false
    if done: citeDlg.editing = false
  if filePicker(citeDlg.pick, citeDlg.path, fmOpen, ["*.bib", "*.ris", "*.txt"], "Import Sources"):
    try:
      let text = readFile(citeDlg.path)
      let got = if citeDlg.path.toLowerAscii.endsWith(".ris") or text.contains("\nTY  - ") or text.startsWith("TY  - "):
                  parseRis(text)
                else: parseBibtex(text)
      for s in got: sources.add s
      save = true
      status = $got.len & tr(" sources imported")
    except CatchableError as e:
      status = tr("Could not read the sources: ") & e.msg
  if save: saveSources()

# ---- Flipbook ---------------------------------------------------------------------------------------------

proc startFlipbook() =
  let bw = curBook()
  if bw == nil:
    status = tr("Flipbook: open a book first (File > New Book)")
    return
  proc go() =
    if flipDlg.path.len == 0: flipDlg.path = picturesDir()
    flipDlg.pick = true
  if storageFor(go): go()

var flipJob: tuple[on: bool; b: Book; dir: string; next, w, h: int; rtl: bool]
  ## (a flipbook being written: a page a frame, the window answering meanwhile)

proc flipbookDialog() =
  if filePicker(flipDlg.pick, flipDlg.path, fmFolder, title = "Export Flipbook To"):
    let bw = curBook()
    if bw == nil or flipJob.on: return
    let b = bw.book
    var clean = ""
    for c in b.name:
      if c notin {'/', '\\', ':', '*', '?', '"', '<', '>', '|'}: clean.add c
    flipJob = (true, b, flipDlg.path / (clean.strip & " " & tr("Flipbook")), 0, 0, 0, b.setup.binding == bindRight)

proc flipbookJob() =
  ## (the flipbook being written: its next page, then its web page)
  if not flipJob.on: return
  let b = flipJob.b
  let i = flipJob.next
  try:
    if i < b.pages.len:
      let (w, h) = writeFlipbookPage(b, flipJob.dir, i)
      if i == 0: (flipJob.w, flipJob.h) = (w, h)
      flipJob.next = i + 1
      status = b.name & ": " & tr("flipbook page ") & $(i + 1) & tr(" of ") & $b.pages.len
      wakeIn(1)
      return
    status = tr("Flipbook: ") & finishFlipbook(b, flipJob.dir, flipJob.w, flipJob.h, flipJob.rtl)
  except CatchableError as e:
    status = tr("Could not write the flipbook: ") & e.msg
  flipJob.on = false

# ---- dialogs and commands ---------------------------------------------------------------------------------

proc layoutPlusDialogs() =
  calendarJob()
  calendarDialog()
  citationsDialog()
  flipbookDialog()
  flipbookJob()

proc layoutPlusCommand(name: string): bool =
  result = true
  case name
  of "Calendar...": startCalendar()
  of "Citations...": citeDlg.open = true
  of "Export Flipbook...": startFlipbook()
  else: result = false
