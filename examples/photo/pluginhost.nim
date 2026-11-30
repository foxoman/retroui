# (included by photo.nim) 5.22's plug-ins and presets of other programs, from retroui/pshost,
# retroui/gmicbridge, retroui/filterfactory and retroui/otherpresets: the .8bf filter plug-ins (run
# on Windows, listed everywhere; those made with Filter Factory run everywhere), the external
# filters of gmic when it is installed, the Plug-in Manager (a folder of one's own, each plug-in on
# or off), and the presets one already has -- raw developer presets (.xmp), actions (.atn), layer
# styles (.asl), custom shapes (.csh), color tables (.3dl).

var
  psPlugs: seq[PsPlugin]              ## the .8bf filters found
  pluginsOff: seq[string]             ## the plug-ins turned off in the Plug-in Manager
  extraPluginDir = ""                 ## a plug-ins folder of one's own (the Plug-in Manager)
  pm: tuple[open: bool; sel: int; pick: bool; path: string; addPick: bool; addPath: string] =
    (false, 0, false, "", false, "")
  gx: tuple[open: bool; filter: int; vals: seq[float]; command: string; bmp: Bitmap; key: string;
            base: Img; err: string] = (false, 0, @[], "", nil, "", Img(), "")

proc pluginOn(name: string): bool = name notin pluginsOff
  ## (a plug-in not turned off in the Plug-in Manager)

proc savePluginSettings() =
  var st = loadSettings(AppData)
  st["plugins.off"] = pluginsOff.join("|")
  st["plugins.folder"] = extraPluginDir
  discard saveSettings(AppData, st)

proc importedDir(kind: string): string = dataDir(AppData) / "Imported" / kind
  ## (where the presets of other programs are kept once imported: Styles, Shapes)

proc loadImported() =
  ## (the styles and shapes imported before: back in their panels)
  for kind, path in walkDir(importedDir("Styles")):
    if kind != pcFile: continue
    try:
      for s in readAsl(readFile(path)): userStyles.add (s.name, s.fx)
    except CatchableError: discard
  for kind, path in walkDir(importedDir("Shapes")):
    if kind != pcFile: continue
    try:
      for s in readCsh(readFile(path)): CustomShapes.add s
    except CatchableError: discard

proc scanPlugins() =
  psPlugs.setLen(0)
  for dir in [pluginsDir(), extraPluginDir]:
    if dir.len > 0: psPlugs.add scanPsPlugins(dir)

proc initPluginHost() =
  let st = loadSettings(AppData)
  if st.hasKey("plugins.off"):
    for n in st["plugins.off"].split('|'):
      if n.len > 0: pluginsOff.add n
  if st.hasKey("plugins.folder"): extraPluginDir = st["plugins.folder"]
  if extraPluginDir.len > 0:
    for f in loadPlugins(extraPluginDir): registerPlugin(f)
  scanPlugins()
  loadImported()

# ---- the menus ---------------------------------------------------------------------------------------

proc psCategories(): seq[string] =
  for p in psPlugs:
    if pluginOn(p.name) and p.category notin result: result.add p.category

proc pluginHostMenu(modern: bool) =
  ## The Plug-ins menu's own part: the Plug-in Manager, the external filters, the .8bf filters by
  ## their categories.
  let d = cur()
  let ok = d != nil and d.mode in editModes
  if modern:
    ci("Plug-in &Manager...", "Plug-in Manager...")
    ci("E&xternal Filters...", "External Filters...", enabled = ok and gmicPath().len > 0)
  else:
    item("Plug-in &Manager...")
    item("E&xternal Filters...", enabled = ok and gmicPath().len > 0)
  if mIndex.on: return
  let cats = psCategories()
  if cats.len > 0: menuSeparator()
  for cat in cats:
    submenu cat.replace("&", "&&"):
      for p in psPlugs:
        if p.category != cat or not pluginOn(p.name): continue
        if menuItem(p.name.replace("&", "&&") & "...", enabled = ok and p.runsHere):
          runCommand("Plug-in: " & p.name)

proc runPsPluginNamed(name: string) =
  let d = cur()
  if d == nil: return
  for p in psPlugs:
    if p.name != name: continue
    if not p.runsHere:
      status = tr("A Windows plug-in: it runs on Windows")
      return
    if not d.needPixels("Plug-in: " & name): return
    d.beginStep(name)
    try:
      d.applyFilter(renderMargin, psPluginFn(p))
      d.endStep()
      status = name
    except PsPluginError as e:
      d.cancelStep()
      status = if e.msg == "Cancelled": tr("Cancelled") else: e.msg
    return

# ---- the Plug-in Manager -------------------------------------------------------------------------------

proc pluginRows(): seq[tuple[name, kind, state: string]] =
  for f in plugins:
    result.add (f.name, tr("Filter Factory") & " · " & f.category, if pluginOn(f.name): tr("On") else: tr("Off"))
  for p in psPlugs:
    result.add (p.name, ".8bf · " & p.category,
                if not pluginOn(p.name): tr("Off") elif p.runsHere: tr("On") else: tr("Windows only"))

proc pluginManagerDialog() =
  if not pm.open: return
  dialog(pm.open, "Plug-in Manager", 640):
    paragraph("The filter plug-ins: those made with Filter Factory (.8bf, .afs, .pff, .rpf) run on every system; " &
              "other .8bf plug-ins run on Windows. Put them in the plug-ins folder, or a folder of your own.",
              color = ui.theme.gray)
    let rows = pluginRows()
    var items: seq[string]
    for r in rows: items.add r.name & "\t" & r.kind & "\t" & r.state
    pm.sel = clamp(pm.sel, 0, max(0, items.high))
    if items.len == 0: label("No plug-ins yet.", color = ui.theme.gray)
    else: listbox(items, pm.sel, rows = 12, w = dp(600), tabs = [260, 520])
    row:
      let has = pm.sel in 0 .. rows.high
      if button(if has and not pluginOn(rows[pm.sel].name): "Turn On" else: "Turn Off", w = dp(100), enabled = has):
        let n = rows[pm.sel].name
        if pluginOn(n): pluginsOff.add n
        else: pluginsOff.keepItIf(it != n)
        savePluginSettings()
      if button("Add Plug-in...", w = dp(120)):
        proc go() =
          if pm.addPath.len == 0: pm.addPath = picturesDir()
          pm.addPick = true
        if storageFor(go): go()
      if button("Rescan", w = dp(90)):
        for f in loadPlugins(pluginsDir()): registerPlugin(f)
        if extraPluginDir.len > 0:
          for f in loadPlugins(extraPluginDir): registerPlugin(f)
        scanPlugins()
        status = $(plugins.len + psPlugs.len) & tr(" plug-ins")
    label("Plug-ins folder:", bold = true)
    label(pluginsDir(), color = ui.theme.gray)
    label("A folder of your own:", bold = true)
    row:
      label(if extraPluginDir.len > 0: extraPluginDir else: tr("None"), color = ui.theme.gray)
      if button("Choose...", w = dp(100)):
        pm.path = if extraPluginDir.len > 0: extraPluginDir else: picturesDir()
        pm.pick = true
      if button("None", w = dp(80), enabled = extraPluginDir.len > 0):
        extraPluginDir = ""
        savePluginSettings()
        scanPlugins()
    label(if gmicPath().len > 0: tr("External filters: gmic at ") & gmicPath()
          else: tr("External filters: install gmic to use its filters"), color = ui.theme.gray)
    row:
      spring()
      if button("Close", isDefault = true, w = dp(86)): pm.open = false
  if filePicker(pm.pick, pm.path, fmFolder, title = "Plug-ins Folder"):
    extraPluginDir = pm.path
    savePluginSettings()
    for f in loadPlugins(extraPluginDir): registerPlugin(f)
    scanPlugins()
  if filePicker(pm.addPick, pm.addPath, fmOpen, ["*.8bf", "*.8BF", "*.afs", "*.pff", "*.rpf"], "Add Plug-in"):
    try:
      createDir(pluginsDir())
      copyFile(pm.addPath, pluginsDir() / pm.addPath.extractFilename)
      for f in loadPlugins(pluginsDir()): registerPlugin(f)
      scanPlugins()
      status = tr("Added ") & pm.addPath.extractFilename
    except CatchableError as e:
      status = tr("Could not add the plug-in: ") & e.msg

# ---- External Filters (gmic) ---------------------------------------------------------------------------

proc startExternalFilters() =
  let d = cur()
  if d == nil or gmicPath().len == 0 or not d.needPixels("External Filters..."): return
  gx.base = d.fittedPart(dp(300), dp(220))
  gx.filter = clamp(gx.filter, 0, gmicFilters().high)
  gx.vals.setLen(0)
  for p in gmicFilters()[gx.filter].params: gx.vals.add p.val
  gx.command = gmicCommand(gmicFilters()[gx.filter], gx.vals)
  gx.bmp = if gx.base.w > 0: imgBitmap(gx.base) else: nil
  gx.key = ""
  gx.err = ""
  gx.open = true

proc externalFiltersDialog() =
  if not gx.open: return
  let d = cur()
  if d == nil:
    gx.open = false
    return
  let fs = gmicFilters()
  var go = false
  dialog(gx.open, "External Filters", 760):
    paragraph("The filters of gmic, a free program installed on this computer. Pick one, set it, look at it " &
              "(it may take a moment), or type a command of its own.", color = ui.theme.gray)
    row([dp(220), dp(220), -1]):
      col:
        var names: seq[string]
        for f in fs: names.add f.category & ": " & f.name
        var k = gx.filter
        if listbox(names, k, rows = 14, w = dp(210)) and k != gx.filter:
          gx.filter = k
          gx.vals.setLen(0)
          for p in fs[k].params: gx.vals.add p.val
          gx.command = gmicCommand(fs[k], gx.vals)
      col:
        let f = fs[gx.filter]
        label(f.name, bold = true)
        if f.params.len == 0: label("No settings.", color = ui.theme.gray)
        for i, p in f.params:
          pushId("gx" & $i)
          if p.dec > 0:
            row:
              label p.label
              var v = gx.vals[i]
              if numberEdit(v, decimals = p.dec, w = dp(70), lo = p.lo, hi = p.hi): gx.vals[i] = v
            var sv = int(round((gx.vals[i] - p.lo) / max(1e-9, p.hi - p.lo) * 1000))
            if slider(sv, 0, 1000, ticks = 0): gx.vals[i] = p.lo + sv.float / 1000 * (p.hi - p.lo)
          else:
            var v = int(gx.vals[i])
            optSlider(p.label, v, int(p.lo), int(p.hi), "")
            gx.vals[i] = v.float
          popId()
        let c = gmicCommand(f, gx.vals)
        if c != gx.key:
          gx.command = c
          gx.key = c
      col:
        if gx.bmp != nil:
          let r = place(gx.bmp.w + 2, gx.bmp.h + 2)
          box(r, ui.theme.frame)
          drawBitmap(inset(r, 1), gx.bmp)
        if button("Look", w = dp(90), enabled = gx.base.w > 0):
          try:
            beginBusy("External Filters")
            try: gx.bmp = imgBitmap(runGmic(gx.command, gx.base, rect(0, 0, gx.base.w, gx.base.h)))
            finally: endBusy()
            gx.err = ""
          except GmicError as e: gx.err = e.msg
        if gx.err.len > 0: label(gx.err, color = color(170, 0, 0))
    row:
      label "Command:"
      pushId("gxcmd")
      edit(gx.command, w = dp(560))
      popId()
    row:
      spring()
      if button("OK", isDefault = true, w = dp(86), enabled = gx.command.strip.len > 0): go = true
      if button("Cancel", w = dp(86)): gx.open = false
  if go:
    gx.open = false
    d.beginStep("External Filter")
    try:
      d.applyFilter(0, gmicFn(gx.command))
      d.endStep()
    except GmicError as e:
      d.cancelStep()
      status = e.msg

# ---- the presets of other programs ---------------------------------------------------------------------

proc actionsOfAtn(data: string): tuple[actions: seq[Action]; skipped: seq[string]] =
  ## (an actions file's actions as Retro Atelier's: the steps it knows done, the others left out --
  ## and named)
  let s = readAtn(data)
  var skipped: seq[string]
  for a in s.actions:
    var act = Action(name: (if s.name.len > 0: s.name & ": " else: "") & a.name)
    for st in a.steps:
      let v = st.settings
      proc nm(k: string; d = 0.0): float = (if v != nil: v[k].num(d) else: d)
      proc en(k: string): string = (if v != nil: v[k].enumValue else: "")
      template cmd(n: string) = act.steps.add ActStep(kind: acCommand, name: n, on: st.enabled)
      template flt(n: string; vs: seq[float]) = act.steps.add ActStep(kind: acFilter, name: n, vals: vs, on: st.enabled)
      case st.event
      of "GsnB", "gaussianBlur": flt("Gaussian Blur", @[nm("Rds ", 1)])
      of "UnsM", "unsharpMask": flt("Unsharp Mask", @[nm("Amnt", 50), nm("Rds ", 1), nm("Thsh")])
      of "MtnB", "motionBlur": flt("Motion Blur", @[nm("Angl"), nm("Dstn", 10)])
      of "Mdn ", "median": flt("Median", @[nm("Rds ", 1)])
      of "HghP", "highPass": flt("High Pass", @[nm("Rds ", 10)])
      of "AdNs", "addNoise":
        flt("Add Noise", @[clamp(nm("Nose", 10), 1.0, 999.0), (if en("Dstr") == "Gsn ": 1.0 else: 0.0), nm("Mnch")])
      of "Shrp", "sharpen": flt("Sharpen", @[])
      of "ShrM", "sharpenMore": flt("Sharpen More", @[])
      of "ShrE", "sharpenEdges": flt("Sharpen Edges", @[])
      of "Blr ", "blur": flt("Blur", @[])
      of "BlrM", "blurMore": flt("Blur More", @[])
      of "Dspc", "despeckle": flt("Despeckle", @[])
      of "Invr", "invert": cmd("Invert")
      of "Dstt", "desaturate": cmd("Desaturate")
      of "Eqlz", "equalize": cmd("Equalize")
      of "Fltn", "flattenImage": cmd("Flatten Image")
      of "MrgV", "mergeVisible": cmd("Merge Visible")
      of "Mrg2", "mergeLayersNew": cmd("Merge Down")
      of "Dplc", "duplicate": cmd("Duplicate Layer")
      of "Crop", "crop": cmd("Crop")
      of "Invs", "inverse": cmd("Inverse")
      of "setd", "set":
        case en("T   ")
        of "Al  ": cmd("All")
        of "None": cmd("None")
        else: skipped.add st.title
      of "Flip", "flip": cmd(if en("Axis") == "Vrtc": "Vertical" else: "Horizontal")
      of "Rtte", "rotateEventEnum":
        act.steps.add ActStep(kind: acRotate, name: "Rotate", vals: @[nm("Angl")], on: st.enabled)
      of "ImgS", "imageSize":
        if v != nil and v["Wdth"] != nil and v["Wdth"].kind == PsdKind.pkUnit and v["Wdth"].unit == "#Pxl" and
           v["Hght"] != nil:
          act.steps.add ActStep(kind: acImageSize, name: "Image Size",
                                vals: @[nm("Wdth"), nm("Hght"), 2, 72], on: st.enabled)
        else: skipped.add st.title
      of "CnvS", "canvasSize":
        if v != nil and v["Wdth"] != nil and v["Wdth"].kind == PsdKind.pkUnit and v["Wdth"].unit == "#Pxl":
          act.steps.add ActStep(kind: acCanvasSize, name: "Canvas Size", vals: @[nm("Wdth"), nm("Hght"), 1, 1],
                                on: st.enabled)
        else: skipped.add st.title
      of "BrgC", "brightnessEvent":
        act.steps.add ActStep(kind: acAdjust, name: "Brightness/Contrast", vals: @[nm("Brgh"), nm("Cntr")],
                              on: st.enabled)
      of "Pstr", "posterization":
        act.steps.add ActStep(kind: acAdjust, name: "Posterize", vals: @[nm("Lvls", 4)], on: st.enabled)
      else: skipped.add st.title
    result.actions.add act
  result.skipped = skipped

proc actionsNote(got: tuple[actions: seq[Action]; skipped: seq[string]]): string =
  result = $got.actions.len & tr(" actions loaded")
  if got.skipped.len > 0:
    result.add "; " & $got.skipped.len & tr(" steps not done here: ") & got.skipped[0 ..< min(4, got.skipped.len)].join(", ")

proc keepImported(kind, path: string) =
  try:
    createDir(importedDir(kind))
    copyFile(path, importedDir(kind) / path.extractFilename)
  except CatchableError: discard

proc importOtherPreset(path, data: string): bool =
  ## A preset file of another program, read as its kind says (true: it was one).
  result = true
  case presetKind(path, data)
  of "develop":
    let p = readDevelopXmp(data, path.splitFile.name)
    saveDevelopPreset(p.name, p.develop)
    if p.layers.steps.len > 0:
      var q = p.layers
      q.category = "My Presets"
      myPresets.add q
      saveMyPresets()
      presetThumbs.key = ""
    status = tr("Develop preset: ") & p.name & (if p.layers.steps.len > 0: tr(" (and its adjustment layers in Adjustments)") else: "")
  of "actions":
    let got = actionsOfAtn(data)
    if not actionsLoaded: loadActions()
    for a in got.actions: actions.add a
    saveActions()
    status = actionsNote(got)
  of "styles":
    let got = readAsl(data)
    for s in got: userStyles.add (s.name, s.fx)
    keepImported("Styles", path)
    status = $got.len & tr(" styles in the Styles panel")
  of "shapes":
    let got = readCsh(data)
    for s in got: CustomShapes.add s
    keepImported("Shapes", path)
    status = $got.len & tr(" shapes in the Shapes panel")
  of "lut":
    if path.toLowerAscii.endsWith(".3dl"): discard parse3dl(data) else: discard parseCube(data)
    luData = "cube:" & data
    luName = path.extractFilename
    status = path.extractFilename & tr(": for Image > Adjust > Color Lookup")
  else: result = false

# ---- dialogs and commands -------------------------------------------------------------------------------

proc pluginDialogs() =
  pluginManagerDialog()
  externalFiltersDialog()
  layoutPlusDialogs()

proc pluginCommand(name: string): bool =
  result = true
  if name.startsWith("Plug-in: "):
    runPsPluginNamed(name["Plug-in: ".len .. ^1])
    return
  case name
  of "Plug-in Manager...": pm.open = true
  of "External Filters...": startExternalFilters()
  else: result = layoutPlusCommand(name)
