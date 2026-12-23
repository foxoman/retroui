## Retro Nim UI -- the kit's own site, made with the kit: the read-me, the guide to every
## control, the syntax, the interface guidelines, the tutorials, the examples, how to build,
## the numbers and what is new, read as they are in the repository.
##
## On a desktop it is a program of 3.1: menus, a tool bar, the pages in a tree beside the
## page read, Back and Forward, a status bar. On a phone (or a narrow window) it is a phone's
## app: a tab bar of its places, a navigation bar with Back, the Gloss look. In a browser
## (`retroweb examples/site.nim --files:...`, as `tools/site.sh` builds it for GitHub Pages)
## the page read is in the address -- a link to it can be shared, and the browser's Back and
## Forward go through the pages read --; links out open in a tab of their own, and the code a
## page names opens on GitHub.
##
##   nim c -r examples/site.nim              (the pages read from this repository)
##   sh tools/site.sh                        (the site, in build/site: Pages' files)
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, tables]
import retroui

const
  Repo = "https://github.com/foxoman/retroui"
  Live = "https://foxoman.github.io/retroui/"
  RepoDir = currentSourcePath().parentDir.parentDir
  siteIcon = staticRead("assets/site-icon.png")
  Home = "README.md"
  News = "CHANGELOG.md"
  Guide = "docs/controls.md"
  Lessons = "tutorials/README.md"
  Manual = "docs/manual/README.md"
  GuideList = "@guide"          # (a phone's lists of pages: no file)
  LessonList = "@lessons"
  AboutPage = "@about"

  Pages = [("Read Me", Home), ("The Everyday Calls", "docs/everyday.md"), ("The Syntax", "docs/syntax.md"),
           ("Interface Guidelines", "docs/hig.md"), ("A Look of Your Own", "docs/customizing.md"),
           ("The System's Features", "docs/system.md"), ("Retro Designer", "docs/designer.md"),
           ("The Examples", "examples/README.md"), ("Building", "BUILDING.md"),
           ("The Desktop Audit", "docs/desktop-audit.md"), ("The Apple Audit", "docs/apple-audit.md"),
           ("The Android Audit", "docs/android-audit.md"),
           ("Speed and Memory", "docs/benchmarks.md"),
           ("What's New", News)]
    ## (the pages of the tree but the guide's and the lessons')

proc rootOf(): string =
  ## (where the pages are: the site's files in a browser, else beside the program or here)
  when defined(wasm): "/app"
  else:
    let d = getAppDir()
    if fileExists(d / Home): d else: RepoDir

let rootDir = rootOf()       # (found once: not the program's folder asked of the system each frame)
template root(): string = rootDir

var
  texts: Table[string, string]           # (the pages read: the file's text)
  guidePages, lessonPages, manualPages: seq[(string, string)]   # (title, path), in their contents' order
  cur = Home                              # the page shown (desktop)
  back, fwd: seq[string]                  # its Back and Forward
  stacks: array[5, seq[string]]           # a phone's: each tab's pages, the shown last
  tab = 0
  treeSel = ""
  treeFor = ""                            # (the page the tree's choice was set for)
  navW = 250
  guideOpen = true
  lessonsOpen = false
  manualOpen = false
  aboutOpen = false
  lastLink = "-"                          # (the address's place, as last seen)
  status = ""
  started = false

proc linksIn(md, prefix: string; dirs: bool): seq[(string, string)] =
  ## (the contents' links: "[Title](guide/x.md)", "[Title](01-hello/)", in order, once each)
  var seen: seq[string]
  var i = max(0, md.find("\n## Contents"))          # (the contents', not the words' before)
  while true:
    let a = md.find("](" & prefix, i)
    if a < 0: break
    let b = md.find(')', a)
    let t0 = md.rfind('[', last = a)
    if b < 0 or t0 < 0: break
    var target = md[a + 2 ..< b]
    let hash = target.find('#')
    if hash >= 0: target = target[0 ..< hash]
    if dirs: target = target.strip(chars = {'/'}) & "/README.md"
    let title = md[t0 + 1 ..< a].replace("*", "")
    if target.endsWith(".md") and target notin seen and title.len > 0:
      seen.add target
      result.add (title, target)
    i = b

proc readPageNow(path: string): string =
  ## (a page's text; What's New: the latest versions, the rest on GitHub)
  result = try: readFile(root() / path)
           except CatchableError: "# Not found\n\nThere is no page `" & path & "` here: [back to the start](" &
                                  relativePath(Home, path.parentDir, '/') & ")."
  if path == News:
    var n = 0
    var at = -1
    var i = 0
    while true:
      i = result.find("\n## ", i + 1)
      if i < 0: break
      inc n
      if n == 7:
        at = i
        break
    if at > 0:
      result = result[0 ..< at] & "\n\n---\n\nThe versions before these: [the whole history](" & Repo &
               "/blob/main/CHANGELOG.md).\n"

proc readPage(path: string): lent string =
  ## (a page's text, read once -- given as it is kept, not a copy each frame)
  if path notin texts: texts[path] = readPageNow(path)
  texts[path]

proc titleOf(path: string): string =
  for (t, p) in Pages: (if p == path: return t)
  for (t, p) in guidePages: (if p == path: return t)
  for (t, p) in lessonPages: (if p == path: return t)
  for (t, p) in manualPages: (if p == path: return t)
  case path
  of Guide: "The Controls Guide"
  of Lessons: "Tutorials"
  of Manual: "The Manual"
  of GuideList: "The Guide"
  of LessonList: "Learn"
  of AboutPage: "About"
  else:
    # (its first heading)
    for line in readPage(path).splitLines:
      if line.startsWith("# "): return line[2 .. ^1].replace("`", "")
    path.extractFilename

proc loadContents() =
  guidePages = linksIn(readPage(Guide), "guide/", false)
  for g in guidePages.mitems: g[1] = "docs/" & g[1]
  lessonPages = linksIn(readPage(Lessons), "", true)
  for l in lessonPages.mitems: l[1] = "tutorials/" & l[1]
  for (t, p) in linksIn(readPage(Manual), "", false):
    if '/' notin p: manualPages.add (t, "docs/manual/" & p)      # (its own pages, not those beside it)

# ---- following a link ------------------------------------------------------------------------------

type LinkTo = object
  page, anchor: string        # a page of the site, and a heading of it ("" its top)
  url: string                 # else an address, opened in the browser

proc norm(path: string): string =
  ## (a path inside the site, its ".." and "." taken out, with "/")
  var parts: seq[string]
  for p in path.replace('\\', '/').split('/'):
    if p == "..":
      if parts.len > 0: discard parts.pop()
    elif p.len > 0 and p != ".": parts.add p
  parts.join("/")

proc resolve(link, here: string): LinkTo =
  if link.startsWith("http://") or link.startsWith("https://") or link.startsWith("mailto:"):
    return LinkTo(url: link)
  let hash = link.find('#')
  let p = if hash >= 0: link[0 ..< hash] else: link
  let anchor = if hash >= 0: link[hash + 1 .. ^1] else: ""
  if p.len == 0: return LinkTo(page: here, anchor: anchor)
  var target = norm(here.parentDir & "/" & p)
  if p.endsWith("/") or dirExists(root() / target):
    if fileExists(root() / target / "README.md"): target = target & "/README.md"
    else: return LinkTo(url: Repo & "/tree/main/" & target)
  if target.endsWith(".md") and fileExists(root() / target): LinkTo(page: target, anchor: anchor)
  else: LinkTo(url: Repo & "/blob/main/" & target & (if anchor.len > 0: "#" & anchor else: ""))

proc liveUrl(path: string): string =
  ## (the site's own apps: beside the page in a browser, the site's elsewhere)
  when defined(wasm): pageUrl(path)
  else: Live & path

proc phoneUi(): bool = isCompact()

proc tabFor(path: string): int =
  case path
  of Home: 0
  of News: 3
  of AboutPage: 4
  else:
    if path.startsWith("tutorials/") or path == LessonList: 2 else: 1

proc show(path, anchor: string; address = true) =
  ## The page `path` (at its heading `anchor`): Back comes back to the one before; the address
  ## says it (`address`; not when the address itself took the browser there).
  if phoneUi():
    let t = tabFor(path)
    if t != tab: tab = t
    if stacks[tab].len == 0 or stacks[tab][^1] != path: stacks[tab].add path
  else:
    if path != cur:
      back.add cur
      fwd.setLen(0)
      cur = path
  markdownJump(path, anchor)
  status = ""
  if address:
    lastLink = (if path == Home and anchor.len == 0: "" else: path & (if anchor.len > 0: "#" & anchor else: ""))
    setPageLink(lastLink)

proc follow(link, here: string) =
  let to = resolve(link, here)
  if to.url.len > 0:
    openUrl(to.url)
    status = "Opened " & to.url
  else: show(to.page, to.anchor)

proc goBack() =
  if back.len == 0: return
  fwd.add cur
  cur = back.pop()
  lastLink = if cur == Home: "" else: cur
  setPageLink(lastLink, step = false)

proc goForward() =
  if fwd.len == 0: return
  back.add cur
  cur = fwd.pop()
  lastLink = if cur == Home: "" else: cur
  setPageLink(lastLink, step = false)

proc followAddress() =
  ## (the address's place changed -- opened with a link, Back or Forward in the browser: that page)
  let l = pageLink()
  if l == lastLink: return
  lastLink = l
  if l.len == 0:
    show(Home, "", address = false)
    return
  let hash = l.find('#')
  let p = norm(if hash >= 0: l[0 ..< hash] else: l)
  let a = if hash >= 0: l[hash + 1 .. ^1] else: ""
  if p == AboutPage or p == GuideList or p == LessonList: show(p, "", address = false)
  elif p.endsWith(".md") and fileExists(root() / p): show(p, a, address = false)

# ---- the page read ---------------------------------------------------------------------------------

proc pageView(path: string) =
  let ev = markdownView(readPage(path), -1, baseDir = keptText(path, root() / path.parentDir), key = path)
  if ev.link.len > 0: follow(ev.link, path)

proc aboutText(): string =
  "# Retro Nim UI " & RetroVersion & "\n\n" &
  "Windows 3.1 style controls for Nim: one immediate-mode program for Windows, macOS, Linux, " &
  "Android, iOS and the web, its controls drawn by the kit itself, its look 3.1's or the Glass " &
  "or Gloss look. This site is an app made with it.\n\n" &
  "- [The source on GitHub](" & Repo & ")\n" &
  "- [Downloads: the apps for Android, the source](" & Repo & "/releases)\n" &
  "- [Retro Atelier in the browser](" & liveUrl("atelier/") & ")\n" &
  "- [The Control Gallery in the browser](" & liveUrl("gallery/") & ")\n\n" &
  "Developed by Sultan Al Isaiee (@foxoman), [www.foxoman.net](https://www.foxoman.net).\n"

# ---- a desktop: menus, a tool bar, the tree beside the page ----------------------------------------

proc treeLabelOf(path: string): string =
  ## (the tree's path of labels to the page, for its choice)
  for (t, p) in guidePages: (if p == path: return "The Controls Guide/" & t)
  for (t, p) in lessonPages: (if p == path: return "Tutorials/" & t)
  for (t, p) in manualPages: (if p == path: return "The Manual/" & t)
  if path == Guide: return "The Controls Guide"
  if path == Lessons: return "Tutorials"
  titleOf(path)

proc setLook(look: UiLook; dark: bool) =
  uiLook = look
  let (l, d) = lookSchemes(look)
  ui.theme = if dark: d else: l
  invalidate()

proc desktop() =
  menubar:
    menu "&File":
      if menuItem("Retro &Atelier", hint = "The picture, drawing and page program, in the browser"):
        openUrl(liveUrl("atelier/"))
      if menuItem("The Control &Gallery", hint = "Every control of the kit, in the browser"):
        openUrl(liveUrl("gallery/"))
      menuSeparator()
      if menuItem("The &Source", hint = "The kit's repository on GitHub"): openUrl(Repo)
      if menuItem("&Downloads", hint = "The releases: the source, the apps for Android"):
        openUrl(Repo & "/releases")
      when not defined(wasm):
        menuSeparator()
        if menuItem("E&xit", hint = "Closes the site"): requestClose()
    menu "&Go":
      if menuItem("&Back", "Alt+Left", enabled = back.len > 0, hint = "The page read before"): goBack()
      if menuItem("&Forward", "Alt+Right", enabled = fwd.len > 0, hint = "The page read after"):
        goForward()
      if menuItem("&Home", "Alt+Home", hint = "The read-me"): show(Home, "")
      menuSeparator()
      if menuItem("The &Controls Guide", checked = cur == Guide): show(Guide, "")
      if menuItem("&Tutorials", checked = cur == Lessons): show(Lessons, "")
      for (t, p) in Pages:
        if p != Home and menuItem(t, checked = cur == p): show(p, "")
    menu "&View":
      let dark = themeIsDark(ui.theme)
      if menuItem("&Windows 3.1", checked = uiLook == lookClassic): setLook(lookClassic, dark)
      if menuItem("&Glass", checked = uiLook == lookGlass): setLook(lookGlass, dark)
      if menuItem("G&loss", checked = uiLook == lookGloss): setLook(lookGloss, dark)
      if menuItem("&Harmony", checked = uiLook == lookHarmony, hint = "Flat"): setLook(lookHarmony, dark)
      if menuItem("&Web", checked = uiLook == lookWeb, hint = "Today's web apps'"): setLook(lookWeb, dark)
      if menuItem("L&umen", checked = uiLook == lookLumen, hint = "Windows 11's"): setLook(lookLumen, dark)
      menuSeparator()
      if menuItem("&Dark", checked = dark, hint = "Light text on dark"): setLook(uiLook, not dark)
    menu "&Help":
      if menuItem("&On GitHub", hint = "This page in the repository"):
        openUrl(Repo & "/blob/main/" & cur)
      menuSeparator()
      if menuItem("&About Retro Nim UI", hint = "The version and its maker"): aboutOpen = true

  toolbar:
    if toolButton(nfArrowLeft, "Back (Alt+Left)", enabled = back.len > 0): goBack()
    if toolButton(nfArrowRight, "Forward (Alt+Right)", enabled = fwd.len > 0): goForward()
    if toolButton(nfHome, "Home (Alt+Home)"): show(Home, "")
    toolSeparator()
    if toolButton(nfImage, "Retro Atelier, in the browser"): openUrl(liveUrl("atelier/"))
    if toolButton(nfPalette, "The Control Gallery, in the browser"): openUrl(liveUrl("gallery/"))
    toolSeparator()
    if toolButton(nfGithub, "This page on GitHub"): openUrl(Repo & "/blob/main/" & cur)

  let hint = menuHint()
  statusbar(if hint.len > 0: hint elif status.len > 0: status else: titleOf(cur),
            "Retro Nim UI " & RetroVersion)

  if hotkeyPressed("Alt+Left"): goBack()
  if hotkeyPressed("Alt+Right"): goForward()
  if hotkeyPressed("Alt+Home"): show(Home, "")

  if treeFor != cur:
    treeFor = cur
    treeSel = treeLabelOf(cur)
    if cur in [Guide] or cur.startsWith("docs/guide/"): guideOpen = true
    if cur.startsWith("tutorials/"): lessonsOpen = true
    if cur.startsWith("docs/manual/"): manualOpen = true
  split(navW, -1, 160, 320):
    tree(treeSel, -1):
      if leaf(titleOf(Home)): show(Home, "")
      branch "The Controls Guide", guideOpen:
        for (t, p) in guidePages:
          if leaf(t): show(p, "")
      branch "Tutorials", lessonsOpen:
        for (t, p) in lessonPages:
          if leaf(t): show(p, "")
      branch "The Manual", manualOpen:
        for (t, p) in manualPages:
          if leaf(t): show(p, "")
      for (t, p) in Pages:
        if p != Home and leaf(t): show(p, "")
    case treeClicked()
    of "The Controls Guide": show(Guide, "")
    of "Tutorials": show(Lessons, "")
    of "The Manual": show(Manual, "")
    else: discard
  do:
    pageView(cur)

  aboutBox(aboutOpen, "Retro Nim UI", RetroVersion,
           ["The kit's own site, made with the kit: every page of its guides, " &
            "the tutorials and the examples."],
           tagline = "Windows 3.1 style controls for Nim", iconPng = siteIcon)

# ---- a phone: a tab bar, a page with Back ----------------------------------------------------------

proc phone() =
  let before = tab
  bottomNav([(nfHome, "Home"), (nfBook, "Guide"), (nfLightbulb, "Learn"), (nfNewspaper, "New"),
             (nfInfo, "About")], tab)
  if tab != before: status = ""
  if stacks[tab].len == 0:
    stacks[tab].add [Home, GuideList, LessonList, News, AboutPage][tab]
  let path = stacks[tab][^1]
  let deeper = stacks[tab].len > 1
  if navBar(titleOf(path), back = if deeper: titleOf(stacks[tab][^2]) else: "") == npBack and deeper:
    discard stacks[tab].pop()
    lastLink = stacks[tab][^1]
    if lastLink == Home: lastLink = ""
    setPageLink(lastLink, step = false)
  case path
  of GuideList, LessonList:
    beginPanel(-1, "site:" & path, plain = true)
    if path == GuideList:
      tableGroup "":
        if tableRow("The Controls Guide", accessory = taChevron).clicked: show(Guide, "")
      tableGroup "Controls":
        for (t, p) in guidePages:
          if tableRow(t, accessory = taChevron).clicked: show(p, "")
      tableGroup "More":
        for (t, p) in Pages:
          if p notin [Home, News] and tableRow(t, accessory = taChevron).clicked: show(p, "")
    else:
      tableGroup "":
        if tableRow("All the lessons", accessory = taChevron).clicked: show(Lessons, "")
      tableGroup "Lessons":
        for (t, p) in lessonPages:
          if tableRow(t, accessory = taChevron).clicked: show(p, "")
    endPanel()
  of AboutPage:
    let ev = markdownView(aboutText(), -1, key = AboutPage)
    if ev.link.len > 0: follow(ev.link, Home)
  else:
    pageView(path)

# ----------------------------------------------------------------------------------------------------

app "Retro Nim UI", 1100, 760, look = "retrosite", id = "retrosite", icon = siteIcon:
  if not started:
    started = true
    loadContents()
    # (a phone: its own look, unless one was chosen)
    if phoneUi() and uiLook == lookClassic: setLook(lookGlass, themeIsDark(ui.theme))
  when defined(wasm): followAddress()        # (a browser's address: where it was opened, Back)
  if phoneUi(): phone()
  else: desktop()
