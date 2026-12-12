# Ramsa TV -- sheets: menus, the add sheet, timers, tracks, the channel's card.
# Part of ramsatv.nim (included there; not a module of its own).
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
# Ramsa TV is free software under the GNU General Public License, version 3 (LICENSE).

# ---- sheets ---------------------------------------------------------------------------------------------------------

proc addSheet() =
  let title = if editId.len > 0: "Change the Playlist" else: "Add a Playlist"
  let ans = modalSheet(addOpen, title):
    if editId.len == 0:
      segmented(["M3U Link", "Xtream", "Portal", "File"], addKind)
      space(dp(6))
    inputField("Name", addName, hint = "Anything you like")
    case addKind
    of 0:
      inputField("The playlist's link", addUrl, hint = "https://.../playlist.m3u",
                 caption = "An M3U or M3U8 list. An Xtream link (get.php?username=...) is read as its account.")
      if button("Paste"): addUrl = getClipboardText().strip
    of 1:
      inputField("Server", addUrl, hint = "http://example.com:8080")
      inputField("User name", addUser)
      inputField("Password", addPass, password = true)
    of 2:
      inputField("Portal", addUrl, hint = "http://example.com/c/")
      inputField("MAC address", addMac, hint = "00:1A:79:00:00:00")
    else:
      label(if filePath.len > 0: filePath.extractFilename else: "No file chosen yet")
      if button("Choose a File..."): fileOpen = true
    if addKind in [0, 3]:
      inputField("Guide link (optional)", addGuide, hint = "https://.../guide.xml.gz",
                 caption = "XMLTV, plain or .gz. Left empty, the one the list names is used.")
  if ans == shDone:
    var s = Source(name: addName.strip, kind: SourceKind(addKind), url: addUrl.strip, user: addUser.strip,
                   pass: addPass, mac: addMac.strip, guide: addGuide.strip)
    if s.kind == skFile: s.url = filePath
    if s.kind == skM3u: discard xtreamOfLink(s.url, s)
    let missing = s.url.len == 0 or (s.kind == skXtream and (s.user.len == 0 or s.pass.len == 0)) or
                  (s.kind == skPortal and s.mac.len < 11)
    if missing:
      toast("Something is still empty")
      addOpen = true
    elif editId.len > 0:
      for i in 0 ..< sources.len:
        if sources[i].id == editId:
          if s.name.len > 0: sources[i].name = s.name
          sources[i].kind = s.kind
          sources[i].url = s.url
          sources[i].user = s.user
          sources[i].pass = s.pass
          sources[i].mac = s.mac
          sources[i].guide = s.guide
          sources[i].etag = ""
          sources[i].modified = ""
      loadFor = ""
      open(editId, fresh = true)
    else: addSource(s)

proc orgJobFor(path, want: string): Job[Table[string, OrgInfo]] =
  ## (a proc of its own: its closure in `sheets` made sheets' room every frame)
  job(proc (): Table[string, OrgInfo] {.gcsafe.} = loadOrg(path, want))

proc sheets() =
  addSheet()
  if filePicker(fileOpen, filePath, patterns = ["*.m3u", "*.m3u8", "*.txt"]): discard
  let pick = actionSheet(srcMenuOpen, "Playlist", ["Refresh Now", "Change...", "Remove"], destructive = 2)
  if pick >= 0:
    case pick
    of 0:
      if srcMenuId != curId: open(srcMenuId, fresh = true) else: startLoad(fresh = true)
    of 1:
      for s in sources:
        if s.id == srcMenuId:
          editId = s.id
          addKind = ord(s.kind)
          addName = s.name
          addUrl = s.url
          addUser = s.user
          addPass = s.pass
          addMac = s.mac
          addGuide = s.guide
          if s.kind == skFile: filePath = s.url
          addOpen = true
    else: removeAsk = true
  block:
    let isLocked = lockedGroup(grpMenuName)
    let g = actionSheet(grpMenuOpen, grpMenuName, [if isLocked: "Unlock This Group" else: "Lock This Group",
                                                   "Delete This Group from the Playlist"], destructive = 1)
    if g == 1: deleteGroup(grpMenuName)
    elif g == 0:
      if pinHash.len == 0: toast("Set a PIN first: Settings, Parental Lock")
      elif isLocked and not unlocked: toast("Open the group with the PIN first")
      else:
        let key = curId & "|" & grpMenuName
        if isLocked: lockedGroups.delete(lockedGroups.find(key))
        else: lockedGroups.add key
        viewKey = "\x01"
        foundFor = "\x01"
        markDirty()
  block:
    # (its title made while it is asked: kept as it was while it closes -- not made each frame)
    var removeTitle {.global.}: string
    if removeAsk:
      var nm = ""
      for s in sources:
        if s.id == srcMenuId: nm = s.name
      removeTitle = "Remove \"" & nm & "\"?"
    if actionSheet(removeAsk, removeTitle, ["Remove the Playlist"], destructive = 0,
                   message = "Its stars and what was watched go with it. Blocks keep their channels.") == 0:
      removeSource(srcMenuId)
  # a channel held: star it, put it in a block, take it out, move it, delete it
  let i = curIdx()
  if i >= 0:
    # (its actions made while it is open, kept as they were while it closes: not made each frame)
    var acts {.global.}: seq[string]
    let inBlock = chMenuBlock >= 0
    let inFavs = chMenuBlock == -2
    let inList = nav.page.startsWith("list:") or nav.page == "home" or plOpen
    if chMenuOpen:
      acts.setLen(0)
      acts.add(if isFav(chMenu): "Out of Your Channels" else: "Keep in Your Channels")
      acts.add "Put in a Block..."
      acts.add "Channel Info"
      if chMenu.kind != ckLive:
        let tk = titleKey(chMenu)
        acts.add(if tk in liked: "Liked  (take it back)" else: "I Like This")
        acts.add(if tk in disliked: "Show on Home Again" else: "Not for Me")
        if canKeep(chMenu): acts.add "Download"
      if inFavs: acts.add ["Move Up", "Move Down", "Move to the Top"]
      if inBlock: acts.add ["Move Up", "Move Down", "Take Out of This Block"]
      var watched = false
      for f in sources[i].recent:
        if same(f, chMenu): watched = true
      if watched: acts.add "Take Out of Recently Watched"
      if not inBlock and not inFavs and inList: acts.add "Delete from the Playlist"
    var red = -1
    for k in 0 ..< acts.len:
      if acts[k] == "Delete from the Playlist" or acts[k] == "Take Out of This Block": red = k
    let a = actionSheet(chMenuOpen, chMenu.name, acts, destructive = red)
    let what = if a >= 0 and a < acts.len: acts[a] else: ""
    case what
    of "Out of Your Channels", "Keep in Your Channels": toggleFav(chMenu)
    of "Put in a Block...": pickOpen = true
    of "Liked  (take it back)", "I Like This": thumb(chMenu, true)
    of "Show on Home Again", "Not for Me": thumb(chMenu, false)
    of "Download": startDownload(chMenu)
    of "Channel Info":
      cardChan = chMenu
      cardOpen = true
    of "Take Out of Recently Watched": forgetWatched(chMenu)
    of "Delete from the Playlist": deleteChannel(chMenu)
    of "Move Up", "Move Down", "Move to the Top", "Take Out of This Block":
      if inFavs:
        template favs: untyped = sources[i].favs
        if chMenuAt >= 0 and chMenuAt < favs.len:
          if what == "Move Up" and chMenuAt > 0: swap(favs[chMenuAt], favs[chMenuAt - 1])
          elif what == "Move Down" and chMenuAt < favs.len - 1: swap(favs[chMenuAt], favs[chMenuAt + 1])
          elif what == "Move to the Top":
            let c = favs[chMenuAt]
            favs.delete(chMenuAt)
            favs.insert(c, 0)
          markDirty()
      elif inBlock and chMenuBlock < blocks.len:
        template items: untyped = blocks[chMenuBlock].items
        if chMenuAt >= 0 and chMenuAt < items.len:
          if what == "Move Up" and chMenuAt > 0: swap(items[chMenuAt], items[chMenuAt - 1])
          elif what == "Move Down" and chMenuAt < items.len - 1: swap(items[chMenuAt], items[chMenuAt + 1])
          elif what == "Take Out of This Block": items.delete(chMenuAt)
          markDirty()
    else: discard
    if actionSheet(clearAsk, "Clear Recently Watched?", ["Clear It"], destructive = 0,
                   message = "Its films start from the beginning again.") == 0:
      clearWatched()
    # (made while it is open, kept while it closes: as the actions above)
    var names {.global.}: seq[string]
    var pickTitle {.global.}: string
    if pickOpen:
      names.setLen(0)
      for b in blocks: names.add b.name
      names.add "New Block..."
      pickTitle = "Put \"" & chMenu.name & "\" in"
    let b = actionSheet(pickOpen, pickTitle, names)
    if b >= 0 and b == names.high:        # (at rest `names` is empty and `b` -1: not "New Block...")
      nameFor = -1
      nameAdds = true
      nameText = ""
      nameOpen = true
      focusFirstText(inDialog = true)
    elif b >= 0: addToBlock(b, chMenu)
    # (its title as it is: an `if` that gives a block's name copies it)
    template blockSheet(title: string): int =
      actionSheet(blkMenuOpen, title, ["Rename...", "Move Earlier", "Delete This Block"], destructive = 2)
    let bm = if blkMenuAt >= 0 and blkMenuAt < blocks.len: blockSheet(blocks[blkMenuAt].name)
             else: blockSheet("Block")
    if bm >= 0 and blkMenuAt >= 0 and blkMenuAt < blocks.len:
      case bm
      of 0:
        nameFor = blkMenuAt
        nameText = blocks[blkMenuAt].name
        nameOpen = true
        focusFirstText(inDialog = true)
      of 1:
        if blkMenuAt > 0: swap(blocks[blkMenuAt], blocks[blkMenuAt - 1])
      else:
        blocks.delete(blkMenuAt)
        nav.goHome()
      markDirty()
    dialog(nameOpen, if nameFor == -3: "New Profile" elif nameFor < 0: "New Block" else: "Rename the Block", 360):
      label "Its name:"
      edit(nameText, hint = "Sports, Kids, Evening news...")
      row:
        spring()
        if button("Cancel"): nameOpen = false
        if button("OK", isDefault = true, enabled = nameText.strip.len > 0):
          if nameFor == -3: newProfile(nameText.strip)
          elif nameFor < 0:
            blocks.add Block(name: nameText.strip)
            if nameAdds: addToBlock(blocks.high, chMenu)
          elif nameFor < blocks.len: blocks[nameFor].name = nameText.strip
          nameOpen = false
          markDirty()
  block:
    let ok = profMenuAt >= 0 and profMenuAt < profiles.len
    let pm = actionSheet(profMenuOpen, if ok: profiles[profMenuAt].name else: "Profile",
                         [if ok and profiles[profMenuAt].kid: "Kids Profile: Off" else: "Kids Profile: On", "Remove"],
                         destructive = 1)
    if pm == 0 and ok:
      profiles[profMenuAt].kid = not profiles[profMenuAt].kid
      saveProfiles()
      if profiles[profMenuAt].kid and pinHash.len == 0: toast("Set a PIN too, to guard it")
    elif pm == 1 and ok:
      if profiles[profMenuAt].id == profile: toast("Go to another profile first")
      else:
        try: removeFile(dataDir(AppKey) / ("ramsatv-" & profiles[profMenuAt].id & ".json"))
        except CatchableError: discard
        profiles.delete(profMenuAt)
        saveProfiles()
  # a channel's card
  if cardOpen and orgFor != cardChan.tvg and not orgAsked and cardChan.tvg.len > 0:
    let path = dataDir(AppKey) / "iptv-org-channels.json"
    let want = cardChan.tvg
    orgFor = want
    org.clear()
    orgJob = orgJobFor(path, want)
    orgAsked = true
  bottomSheet(cardOpen, cardChan.name):
    let c = cardChan
    label((if c.group.len > 0: c.group else: KindNames[c.kind]) &
          (if hasCur(): "   \xC2\xB7   " & sources[srcIdxOf(c)].name else: ""), color = ui.theme.gray)
    let t = getTime().toUnix
    var list: seq[Programme]
    if c.tvg in guide: list = guide[c.tvg]
    elif plOpen and plAt >= 0 and plAt < plList.len and same(plList[plAt], c): list = epg
    var shownAny = false
    for p in list:
      if p.stop > t and p.start < t + 6 * 3600:
        label((if p.start <= t: "Now: " else: fromUnix(p.start).local.format("HH:mm") & "  ") & p.title, bold = p.start <= t)
        if p.about.len > 0 and p.start <= t: paragraph(p.about, color = ui.theme.gray)
        shownAny = true
    if not shownAny: label("No guide for this channel.", color = ui.theme.gray)
    let id = c.tvg.split('@')[0]
    if id in org:
      let o = org[id]
      if o.country.len > 0: label("Country: " & o.country)
      if o.categories.len > 0: label("Kind: " & o.categories)
      if o.network.len > 0: label("Network: " & o.network)
      if o.website.len > 0:
        if link(o.website): openUrl(o.website)
    elif orgAsked: shimmer(3)
    if plOpen and plAt >= 0 and plAt < plList.len and same(plList[plAt], c) and exo[0].format.len > 0:
      label("Stream: " & exo[0].format)
    if c.url.len > 0 and c.url in dead: label("Offline when last looked", color = color(214, 110, 110))
    row:
      if button("Play", isDefault = true):
        cardOpen = false
        watch([c], 0)
      if button(if isFav(c): "Starred" else: "Star"): toggleFav(c)
  # a trailer: YouTube's own player in the app where there is one, else YouTube itself
  bottomSheet(trailerOpen, "Trailer"):
    when defined(android):
      # (a page of the app's own address with YouTube's player in it: YouTube asks who embeds
      # it, and a bare embed address answered "Error 153")
      const origin = "https://net.foxoman.ramsatv"
      discard webView("html:<!doctype html><meta name=viewport content='width=device-width,initial-scale=1'>" &
        "<meta name=referrer content=strict-origin-when-cross-origin>" &
        "<style>html,body{margin:0;background:#000;height:100%;overflow:hidden}#p{width:100%;height:100%}</style>" &
        "<div id=p></div><script>function onYouTubeIframeAPIReady(){new YT.Player('p',{videoId:'" & info.trailer &
        "',width:'100%',height:'100%',playerVars:{autoplay:1,playsinline:1,rel:0,origin:'" & origin &
        "',widget_referrer:'" & origin & "'},events:{onReady:function(e){e.target.playVideo()}}})}</script>" &
        "<script src='https://www.youtube.com/iframe_api'></script>",
        height = min(dp(300), ui.h div 2), key = "trailer:" & info.trailer)
    else: label("YouTube plays the trailer.", color = ui.theme.gray)
    if button("Open in YouTube"): openUrl("https://www.youtube.com/watch?v=" & info.trailer)
  block:
    # (made while it is open, kept while it closes: the episodes' seasons were listed each frame)
    var seasons {.global.}: seq[string]
    if seasonOpen:
      seasons.setLen(0)
      for e in epList:
        if e.group notin seasons: seasons.add e.group
    let sp = actionSheet(seasonOpen, "Season", seasons)
    if sp >= 0: seasonSel = sp
  # the parental PIN: asked for, or set
  dialog(pinOpen, if pinNew: "Set a PIN" else: "Parental PIN", 320):
    label(if pinNew: "A PIN of four digits or more:" else: "The PIN:")
    edit(pinText, password = true, hint = "PIN")
    row:
      spring()
      if button("Cancel"): pinOpen = false
      if button("OK", isDefault = true, enabled = pinText.strip.len >= 4):
        if pinNew:
          pinHash = hashPin(pinText)
          unlocked = true
          markDirty()
          pinOpen = false
          toast("The PIN is set. Hold a group to lock it.")
        elif hashPin(pinText) == pinHash:
          unlocked = true
          viewKey = "\x01"
          foundFor = "\x01"
          pinOpen = false
          if pinThen.startsWith("profile:"): switchProfile(pinThen[8 .. ^1])
          elif pinThen.startsWith("tab:"): setTab(parseInt(pinThen[4 .. ^1]))
          elif pinThen.len > 0: nav.push(pinThen)
        else:
          pinText = ""
          toast("That is not the PIN")
  if filePicker(restoreOpen, restorePath, patterns = ["*.json"]):
    try:
      let j = parseJson(readFile(restorePath))
      if j{"sources"} == nil or j{"sources"}.kind != JArray: raise newException(ValueError, "not a backup")
      copyFile(restorePath, keepFile())
      resetAll()
      applyColors()
      applyLanguage()
      toast("The backup is back")
    except CatchableError: toast("That file is not a Ramsa TV backup")
  let rm = actionSheet(recMenuOpen, recMenuPath.extractFilename, ["Share or Save Elsewhere", "Delete"], destructive = 1)
  if rm == 0:
    if not shareFile(recMenuPath): toast("Kept in " & recDir())
  elif rm == 1:
    try: removeFile(recMenuPath)
    except CatchableError: discard
    recListed = -100_000
  let rf = actionSheet(refreshOpen, "Fetch the playlist again", RefreshNames)
  if rf >= 0:
    optRefresh = rf
    markDirty()
  # (its choices made while it is open, kept as they were while it closes: not made each frame)
  var sleepNames {.global.}: seq[string]
  if sleepOpen:
    sleepNames.setLen(0)
    for n, name in SleepNames:
      sleepNames.add(if n == 0 and sleepAt > 0: "Off (" & $((sleepAt - ui.now) div 60_000 + 1) & " min left)"
                     else: name)
  let sl = actionSheet(sleepOpen, "Sleep Timer", sleepNames)
  if sl >= 0:
    sleepAt = if SleepMinutes[sl] > 0: ui.now + SleepMinutes[sl] * 60_000 else: 0
    if sleepAt > 0: toast("The channel stops in " & SleepNames[sl], glyph = nfMoon)
  playerSheets()
  quickCard()
  aboutBox(aboutOpen, "Ramsa TV", TvVersion,
           ["A player for your own TV playlists, made with Retro Nim UI: M3U links and files, " &
            "Xtream Codes accounts (live, films, series, the guide, catch-up) and Stalker portals; " &
            "a search everywhere, blocks you name, the guide, recording. It comes with no channels " &
            "of its own.",
            "Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net"],
           tagline = "\xD8\xB1\xD9\x85\xD8\xB3\xD8\xA9  \xC2\xB7  watch together", iconPng = IconPng,
           credits = ["Free software under the GNU General Public License, version 3: its source is the developer's to give you.",
                      "The player: ExoPlayer (AndroidX Media3) and Guava, Apache License 2.0",
                      "Sound decoders (AC-3, E-AC-3, DTS, TrueHD): FFmpeg, built under the GPL version 3",
                      "Ratings, when you give your key: OMDb",
                      "Film details, when you give your key: The Movie Database. This product uses the TMDB API but is not endorsed or certified by TMDB."],
           url = "https://github.com/foxoman/retroui")
