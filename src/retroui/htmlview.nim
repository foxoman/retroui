## Web pages and HTML in the window.
##
## - `htmlView`, `htmlBlock`: HTML as mail and help pages have it, laid out
##   by the kit itself (`htmllayout`): style sheets and `style` attributes
##   (`htmlcss`), the old attributes (`bgcolor`, `width`, `align`,
##   `cellpadding`, `<font>`...), blocks with margins, padding, borders and
##   backgrounds, tables with real column widths (nested as newsletters
##   nest them), floats, lists, quotes as mail apps show replies, pictures
##   made to fit, right-to-left paragraphs. What a mail hides (a
##   newsletter's "preheader") stays hidden. Scrolls with the wheel, a
##   finger, the scroll bar and the keys; links show the hand and are
##   reported when clicked; text is selected with the mouse and copied
##   with Ctrl+C (Ctrl+A: all of it). Given a `zoom`, it zooms as a
##   browser does -- Ctrl+wheel, Ctrl+plus, minus and 0, two fingers
##   pinching -- laid out again at the new size, the same lines in view.
##   No page can run code or reach the network: scripts are never run,
##   forms are left out, and pictures come from the page itself (`data:`),
##   from files next to it (`baseDir`, never outside it) or from the app
##   (`images`): what is not there is listed in `HtmlEvent.wantedImages`
##   for the app to fetch (then `htmlImagesChanged`).
## - `htmlToText`: the plain text of a mail; `htmlToMarkdown`, `htmlTitle`.
## - `webView`: a web page. With the system's engine (`engine = weSystem`,
##   $RETRO_WEB=system; the default in an Android app) it is the system's own
##   browser placed over the widget -- WebView2, WKWebView, WebKitGTK,
##   Android's WebView (`webnative`) -- whose scripts talk to the app
##   (`retro.post`, `webPost`, `webRun`). With the kit's own, local pages
##   (`file://`, paths, `html:` text) are shown with `htmlView`, and pages
##   on the web get a button that opens them in the browser.
##
## .. code-block:: nim
##   let ev = htmlView(readFile("help/index.html"), baseDir = "help")
##   if ev.link.len > 0: discard openUrl(ev.link)
##
##   # a mail: its pictures from the app (cid: parts, the web when allowed)
##   let m = htmlView(body, key = "mail", images = proc (src: string): Bitmap =
##     pictures.getOrDefault(src))
##   for src in m.wantedImages: fetchLater(src)   # ... then htmlImagesChanged()
##
##   # a mail the reader zooms (the app keeps the size in its settings)
##   discard htmlView(body, settings.mailZoom, key = "mail")
##
##   let w = webView("https://nim-lang.org", key = "docs", engine = weSystem)
##   for m in w.messages: echo "the page says ", m   # retro.post(text) in its scripts
##   if w.back: requestClose()      # Back with no page before (Android)

import std/[strutils, tables, os, hashes, times, base64, math, json, random]
import std/unicode except strip   # (its strip cuts letters: docs/nim-bugs.md)
import uirelays/target   # (androidApp: an APK, not a program in Termux)
import core, widgets, markdown, pixelicons, nerdicons, imaging, htmldom, htmllayout, htmlcss
import webp, gifanim, frameprof, gpubackend
import uirelays/[services, input]
import webnative
import memwatch                    # (0.99.33: pages hidden let go when memory runs short)
export webnative.WebPermission, webnative.WebDownload, webnative.webPageBase, webnative.webFramesBySnapshot
export webnative.webShareProcess   # (0.99.34)
export webnative.WebSecurity, webnative.WebMenu, webnative.WebCapability, webnative.WebRuleAction,
       webnative.WebRule, webnative.WebInjection   # (0.99.32: a browser's)

export htmldom.decodeEntities, htmldom.htmlEscape

template th: untyped = ui.theme

# ---- limits: what a hostile page can cost ---------------------------------------------------

const
  MaxOut = 6_000_000         ## bytes of Markdown made
  MaxNest = 10               ## lists and quotes in each other
  MaxCols = 50               ## table columns (in Markdown)
  MaxRows = 5000             ## table rows (in Markdown)
  MaxPicture = 2048          ## a picture is made no bigger than this
  MaxDataUri = 12_000_000    ## bytes of a `data:` picture read
  WebRoundsInFrame = not androidApp and not defined(wasm) and
    (defined(linux) or defined(freebsd) or defined(openbsd) or defined(netbsd) or defined(dragonfly))
    ## (0.99.44: WebKitGTK's page with round corners drawn in the frame, through them -- its view
    ## put in the window is an X window of square corners)

const
  skipTags = ["head", "script", "style", "template", "iframe", "object", "embed",
              "svg", "math", "canvas", "video", "audio", "form", "select", "button",
              "textarea", "datalist", "dialog", "map", "frameset", "frame", "applet",
              "meta", "link", "base", "noembed", "noframes", "title", "xmp", "option",
              "optgroup", "label", "output", "progress", "meter", "picture", "source",
              "track", "param", "plaintext"]
  blockTags = ["html", "body", "div", "p", "section", "article", "header", "footer",
               "main", "nav", "aside", "figure", "figcaption", "address", "center",
               "details", "summary", "hgroup", "h1", "h2", "h3", "h4", "h5", "h6",
               "ul", "ol", "li", "dl", "dt", "dd", "blockquote", "pre", "table",
               "caption", "thead", "tbody", "tfoot", "tr", "td", "th", "hr", "menu",
               "dir", "fieldset", "legend", "noscript", "search", "listing"]

# ---- to Markdown ------------------------------------------------------------------------------

type
  Inl = object
    ## A paragraph being made.
    buf: string
    lastSpace: bool            ## the text so far ends in white space
    visible: bool              ## something shows
    pendingBreak: bool         ## a line break before what comes next
    inLink: bool
  Conv = object
    size: int                  ## Markdown made so far

proc esc(buf: var string; r: string) =
  ## Text, with what Markdown would read as markup escaped.
  for c in r:
    if c in {'!'..'/', ':'..'@', '['..'`', '{'..'~'}: buf.add '\\'
    buf.add c

proc safeUrl(u: string): string =
  ## `u` as a link may take it: "" for scripts; spaces, brackets and pipes
  ## made harmless.
  var t = ""
  for c in u:
    if c notin {'\0'..' ', '\x7F'} or c == ' ': t.add c
  t = t.strip
  var scheme = ""
  for c in t:
    if c in {' ', '\t'}: continue
    if c == ':': break
    scheme.add c.toLowerAscii
    if scheme.len > 12: break
  if scheme in ["javascript", "vbscript", "data"] and ':' in t: return ""
  for c in t:
    case c
    of '<': result.add "%3C"
    of '>': result.add "%3E"
    of '(': result.add "%28"
    of ')': result.add "%29"
    of '|': result.add "%7C"
    of '\\': result.add '/'
    else: result.add c

proc emitText(st: var Inl; t: string; c: var Conv) =
  ## Text into the paragraph, white space collapsed.
  for r in t.runes:
    let isSpace = int(r) in {9, 10, 12, 13, 32}
    if isSpace:
      if not st.lastSpace and st.visible and not st.pendingBreak:
        st.buf.add ' '
        st.lastSpace = true
      continue
    if st.pendingBreak and st.visible:
      while st.buf.endsWith(" "): st.buf.setLen(st.buf.len - 1)
      st.buf.add "<br>"
    st.pendingBreak = false
    st.buf.esc($r)
    st.lastSpace = false
    st.visible = true
  c.size += t.len

proc lineBreak(st: var Inl) =
  ## A break before the next text (none at the start, none twice).
  if st.visible: st.pendingBreak = true
  st.lastSpace = true

proc styleAttrColor(n: HNode): string =
  ## "#rrggbb" of the text color an element asks for, or "".
  var col = Color()
  if n.tag == "font": col = cssColor(n.attr("color"))
  let style = n.attr("style")
  if style.len > 0:
    for decl in style.split(';'):
      let k = decl.find(':')
      if k > 0 and decl[0 ..< k].strip.toLowerAscii == "color":
        col = cssColor(decl[k + 1 .. ^1].strip.split(' ')[0])
  if col.a == 0: return ""
  "#" & toHex(int(col.r), 2) & toHex(int(col.g), 2) & toHex(int(col.b), 2)

proc rawText(n: HNode; buf: var string) =
  ## The text of `n` as it is (preformatted): line breaks kept.
  if n.tag.len == 0:
    buf.add n.text
    return
  if n.tag in skipTags and n.tag notin ["xmp", "plaintext"]: return
  if n.tag == "br":
    buf.add '\n'
    return
  let blocky = n.tag in ["p", "div", "li", "tr", "h1", "h2", "h3", "h4", "h5", "h6"]
  if blocky and buf.len > 0 and not buf.endsWith("\n"): buf.add '\n'
  for k in n.kids: rawText(k, buf)
  if blocky and not buf.endsWith("\n"): buf.add '\n'

proc inline(c: var Conv; n: HNode; st: var Inl; depth: int)

proc wrapped(c: var Conv; n: HNode; st: var Inl; depth: int; open, close: string) =
  ## The children of `n` between `open` and `close` (left out when empty).
  let saved = (st.buf.len, st.visible, st.pendingBreak, st.lastSpace)
  st.buf.add open
  let inner = st.buf.len
  for k in n.kids: c.inline(k, st, depth + 1)
  if st.buf.len == inner:
    st.buf.setLen(saved[0])
    (st.visible, st.pendingBreak, st.lastSpace) = (saved[1], saved[2], saved[3])
  else:
    st.buf.add close

proc inline(c: var Conv; n: HNode; st: var Inl; depth: int) =
  if c.size > MaxOut: return
  if n.tag.len == 0:
    st.emitText(n.text, c)
    return
  if n.tag in skipTags: return
  if depth > MaxDepth:
    var t = ""
    rawText(n, t)
    st.emitText(t, c)
    return
  case n.tag
  of "br":
    while st.buf.endsWith(" "): st.buf.setLen(st.buf.len - 1)
    if st.visible:
      st.buf.add "<br>"
      st.pendingBreak = false
    st.lastSpace = true
  of "b", "strong": c.wrapped(n, st, depth, "<b>", "</b>")
  of "i", "em", "cite", "var", "dfn": c.wrapped(n, st, depth, "<i>", "</i>")
  of "u", "ins": c.wrapped(n, st, depth, "<u>", "</u>")
  of "s", "strike", "del": c.wrapped(n, st, depth, "<s>", "</s>")
  of "code", "kbd", "samp", "tt": c.wrapped(n, st, depth, "<code>", "</code>")
  of "mark": c.wrapped(n, st, depth, "<mark>", "</mark>")
  of "q": c.wrapped(n, st, depth, "<q>", "</q>")
  of "font", "span":
    let col = styleAttrColor(n)
    if col.len > 0: c.wrapped(n, st, depth, "<font color=\"" & col & "\">", "</font>")
    else:
      for k in n.kids: c.inline(k, st, depth + 1)
  of "a":
    let href = safeUrl(n.attr("href"))
    if href.len == 0 or st.inLink or href.startsWith("#") and href.len == 1:
      for k in n.kids: c.inline(k, st, depth + 1)
      return
    if st.pendingBreak and st.visible:
      st.buf.add "<br>"
      st.pendingBreak = false
    let start = st.buf.len
    let wasVisible = st.visible
    st.buf.add '['
    let inner = st.buf.len
    st.inLink = true
    for k in n.kids: c.inline(k, st, depth + 1)
    st.inLink = false
    if st.buf.len == inner:
      st.buf.esc(n.attr("href").strip)       # a link without words: its address
      st.visible = true
    while st.buf.endsWith(" "): st.buf.setLen(st.buf.len - 1)
    if st.buf.len == inner:
      st.buf.setLen(start)
      st.visible = wasVisible
      return
    st.buf.add "](<" & href & ">)"
    st.lastSpace = false
  of "img":
    let src = safeUrl(n.attr("src"))
    let alt = strutils.splitWhitespace(n.attr("alt")).join(" ")
    if src.len == 0:
      if alt.len > 0: st.emitText(alt, c)
      return
    if st.pendingBreak and st.visible:
      st.buf.add "<br>"
      st.pendingBreak = false
    if not st.lastSpace and st.visible: st.buf.add ' '
    st.buf.add "!["
    st.buf.esc(alt)
    st.buf.add "](<" & src & ">)"
    st.visible = true
    st.lastSpace = false
  of "input":
    # a task list's check box (forms are left out)
    if n.attr("type").toLowerAscii == "checkbox":
      var checked = false
      for (k, _) in n.attrs:
        if k == "checked": checked = true
      st.emitText(if checked: "\u2611 " else: "\u2610 ", c)
  of "li":
    st.lineBreak()
    st.emitText("\u2022 ", c)
    for k in n.kids: c.inline(k, st, depth + 1)
    st.lineBreak()
  of "td", "th":
    if st.visible and not st.pendingBreak: st.emitText(" \u00B7 ", c)
    for k in n.kids: c.inline(k, st, depth + 1)
  of "hr":
    st.lineBreak()
  of "pre", "listing":
    st.lineBreak()
    var t = ""
    rawText(n, t)
    let lines = t.strip(leading = false).split('\n')
    if st.pendingBreak and st.visible: st.buf.add "<br>"
    st.pendingBreak = false
    st.buf.add "<code>"
    for k, line in lines:
      if k > 0: st.buf.add "<br>"
      st.buf.esc(line.replace("\t", "    "))
    st.buf.add "</code>"
    st.visible = true
    st.lineBreak()
  else:
    if n.tag in blockTags:
      st.lineBreak()
      for k in n.kids: c.inline(k, st, depth + 1)
      st.lineBreak()
    else:
      for k in n.kids: c.inline(k, st, depth + 1)

proc blocks(c: var Conv; kids: seq[HNode]; depth, nest: int): seq[string]

proc addBlock(result: var seq[string]; lines: seq[string]) =
  if lines.len == 0: return
  if result.len > 0: result.add ""
  result.add lines

proc tableLines(c: var Conv; n: HNode; depth: int): seq[string] =
  var rows: seq[tuple[node: HNode; head: bool]]
  var caption = ""
  for k in n.kids:
    case k.tag
    of "tr": rows.add (k, false)
    of "thead", "tbody", "tfoot":
      for kk in k.kids:
        if kk.tag == "tr": rows.add (kk, k.tag == "thead")
    of "caption":
      var st = Inl(lastSpace: true)
      for kk in k.kids: c.inline(kk, st, depth + 1)
      caption = st.buf.strip
    else: discard
    if rows.len >= MaxRows: break
  if rows.len == 0:
    # a table without rows: its text
    var st = Inl(lastSpace: true)
    for k in n.kids: c.inline(k, st, depth + 1)
    if st.visible: result.add st.buf.strip
    return
  var cells: seq[seq[string]]
  var aligns: seq[char]
  var allTh: seq[bool]
  for (r, head) in rows:
    var row: seq[string]
    var thOnly = true
    var any = false
    for cell in r.kids:
      if cell.tag notin ["td", "th"]: continue
      any = true
      if cell.tag == "td": thOnly = false
      var st = Inl(lastSpace: true)
      for kk in cell.kids: c.inline(kk, st, depth + 1)
      let col = row.len
      if col >= MaxCols: break
      row.add st.buf.strip
      var a = cell.attr("align").toLowerAscii
      let style = cell.attr("style").toLowerAscii
      let ta = style.find("text-align")
      if ta >= 0:
        let rest = style[ta .. ^1]
        if "center" in rest.split(';')[0]: a = "center"
        elif "right" in rest.split(';')[0]: a = "right"
      while aligns.len <= col: aligns.add '\0'
      if aligns[col] == '\0' and a in ["center", "right", "left"]: aligns[col] = a[0]
      var span = 1
      try: span = clamp(parseInt(cell.attr("colspan").strip), 1, MaxCols)
      except ValueError: discard
      for _ in 1 ..< span:
        if row.len < MaxCols: row.add ""
    cells.add row
    allTh.add (head or (any and thOnly))
  var ncols = 1
  for r in cells: ncols = max(ncols, r.len)
  ncols = min(ncols, MaxCols)
  proc line(r: seq[string]): string =
    result = "|"
    for k in 0 ..< ncols:
      result.add ' '
      result.add(if k < r.len: r[k] else: "")
      result.add " |"
  if caption.len > 0:
    result.add "<b>" & caption & "</b>"
    result.add ""
  var first = 0
  if allTh[0]:
    result.add line(cells[0])
    first = 1
  else:
    result.add line(newSeq[string](ncols))        # no header row
  var d = "|"
  for k in 0 ..< ncols:
    let a = if k < aligns.len: aligns[k] else: '\0'
    d.add(case a
          of 'c': " :---: |"
          of 'r': " ---: |"
          else: " --- |")
  result.add d
  for k in first ..< cells.len: result.add line(cells[k])
  if cells.len == first:
    result.add line(newSeq[string](ncols))

proc blockOf(c: var Conv; n: HNode; depth, nest: int): seq[string] =
  result = @[]         # (a value at once: see tools/writecheck.py)
  if c.size > MaxOut or n.tag in skipTags: return
  if depth > MaxDepth:
    var st = Inl(lastSpace: true)
    c.inline(n, st, depth)
    if st.visible: result.add st.buf.strip
    return
  case n.tag
  of "h1", "h2", "h3", "h4", "h5", "h6":
    var st = Inl(lastSpace: true)
    for k in n.kids: c.inline(k, st, depth + 1)
    if st.visible:
      result.add repeat('#', ord(n.tag[1]) - ord('0')) & " " & st.buf.strip
  of "hr":
    result.add "---"
  of "pre", "listing":
    var t = ""
    rawText(n, t)
    if t.startsWith("\n"): t = t[1 .. ^1]
    if t.startsWith("\r\n"): t = t[2 .. ^1]
    while t.endsWith("\n") or t.endsWith("\r"): t.setLen(t.len - 1)
    var lang = ""
    for k in n.kids:
      if k.tag == "code":
        for cls in strutils.splitWhitespace(k.attr("class")):
          if cls.startsWith("language-"): lang = cls[9 .. ^1]
          elif cls.startsWith("lang-"): lang = cls[5 .. ^1]
    var run, longest = 0
    for ch in t:
      if ch == '`':
        inc run
        longest = max(longest, run)
      else: run = 0
    let fence = repeat('`', max(3, longest + 1))
    var l = ""
    for ch in lang:
      if ch.isAlphaNumeric or ch in {'-', '+', '#', '.'}: l.add ch
    result.add fence & l
    for line in t.replace("\r\n", "\n").split('\n'): result.add line.replace("\t", "    ")
    result.add fence
    c.size += t.len
  of "blockquote":
    if nest >= MaxNest:
      result = c.blocks(n.kids, depth + 1, nest); return
    for line in c.blocks(n.kids, depth + 1, nest + 1):
      result.add(if line.len == 0: ">" else: "> " & line)
  of "ul", "ol", "menu", "dir":
    let ordered = n.tag == "ol"
    var num = 1
    if ordered:
      try: num = clamp(parseInt(n.attr("start").strip), 0, 999_999_999)
      except ValueError: discard
    if nest >= MaxNest:
      # too deep: items as lines with bullets
      var st = Inl(lastSpace: true)
      c.inline(n, st, depth)
      if st.visible: result.add st.buf.strip
      return
    var items: seq[seq[string]]
    for k in n.kids:
      if k.tag == "li":
        items.add c.blocks(k.kids, depth + 1, nest + 1)
      elif k.tag.len == 0 and k.text.strip.len == 0:
        continue
      elif k.tag in skipTags:
        continue
      else:
        # something else in the list: with the item before, or one of its own
        let lines = if k.tag in blockTags: c.blockOf(k, depth + 1, nest + 1)
                    else:
                      var st = Inl(lastSpace: true)
                      c.inline(k, st, depth + 1)
                      (if st.visible: @[st.buf.strip] else: @[])
        if lines.len == 0: continue
        if items.len > 0: items[^1].addBlock(lines)
        else: items.add lines
    for k, item in items:
      let marker = if ordered: $(num + k) & ". " else: "- "
      let pad = spaces(marker.len)
      if item.len == 0:
        result.add marker.strip
        continue
      result.add marker & item[0]
      for line in item[1 .. ^1]:
        result.add(if line.len == 0: "" else: pad & line)
  of "dl":
    for k in n.kids:
      case k.tag
      of "dt":
        var st = Inl(lastSpace: true)
        for kk in k.kids: c.inline(kk, st, depth + 1)
        if st.visible: result.addBlock(@["<b>" & st.buf.strip & "</b>"])
      of "dd":
        var lines: seq[string]
        for line in c.blocks(k.kids, depth + 1, nest):
          lines.add(if line.len == 0: "" else: "\u00A0\u00A0\u00A0\u00A0\u00A0\u00A0" & line)
        result.addBlock(lines)
      else:
        if k.tag.len > 0: result.addBlock(c.blockOf(k, depth + 1, nest))
  of "table":
    result = c.tableLines(n, depth)
  of "li":
    let item = c.blocks(n.kids, depth + 1, nest + 1)
    if item.len > 0:
      result.add "- " & item[0]
      for line in item[1 .. ^1]: result.add(if line.len == 0: "" else: "  " & line)
  of "caption", "summary", "legend", "figcaption", "dt":
    var st = Inl(lastSpace: true)
    for k in n.kids: c.inline(k, st, depth + 1)
    if st.visible: result.add "<b>" & st.buf.strip & "</b>"
  else:
    result = c.blocks(n.kids, depth + 1, nest)

proc blocks(c: var Conv; kids: seq[HNode]; depth, nest: int): seq[string] =
  var st = Inl(lastSpace: true)
  template flush() =
    if st.visible:
      let t = st.buf.strip
      if t.len > 0: result.addBlock(@[t])
    st = Inl(lastSpace: true)
  for k in kids:
    if c.size > MaxOut: break
    if k.tag.len > 0 and k.tag in blockTags and k.tag notin ["td", "th", "tr"]:
      flush()
      result.addBlock(c.blockOf(k, depth, nest))
    else:
      c.inline(k, st, depth)
  flush()

var convCache: seq[tuple[h: Hash; n: int; md, title: string]]

proc convert(html: string): tuple[md, title: string] =
  let h = hash(html)
  for i, e in convCache:
    if e.h == h and e.n == html.len:
      if i > 0:
        let x = convCache[i]
        convCache.delete(i)
        convCache.insert(x, 0)
      return (convCache[0].md, convCache[0].title)
  let hd = parseHtml(html)
  let title = hd.title
  var c = Conv()
  let lines = c.blocks(hd.root.kids, 0, 0)
  result = (lines.join("\n"), title)
  convCache.insert((h, html.len, result.md, result.title), 0)
  if convCache.len > 4: convCache.setLen(4)

proc htmlToMarkdown*(html: string): string =
  ## `html` as Markdown the kit draws (inline styles kept as the few HTML
  ## tags `markdown` understands). Scripts, styles, frames and forms are
  ## left out.
  convert(html).md

proc htmlTitle*(html: string): string =
  ## The page's `<title>` ("" when it has none).
  convert(html).title


# ---- pictures ---------------------------------------------------------------------------------

type
  HtmlImageSource* = proc (src: string): Bitmap {.closure.}
    ## A picture for an <img src>, or an empty Bitmap (w = 0) when there is none (yet)

var
  imgVersion = 0
  picCache: Table[string, Bitmap]      ## (folder, src): the picture, or nil
  dataPics: Table[Hash, Bitmap]        ## `data:` pictures, decoded

proc htmlImagesChanged*() =
  ## A picture arrived (the app has one now for a src it was asked for):
  ## the views lay their pages out again, with it.
  inc imgVersion
  picCache.clear()
  ui.redraw = true

proc decodePicture(data: string): Bitmap =
  ## PNG, JPEG, GIF (its first frame), BMP or WebP bytes; nil when they are
  ## none of these, or damaged.
  result = nil         # (a value at once: see tools/writecheck.py)
  if data.len < 8: return
  try:
    if data.startsWith("\x89PNG"): result = decodePng(data)
    elif data[0] == '\xFF' and data[1] == '\xD8': result = decodeJpeg(data)
    elif data.startsWith("GIF8"):
      let f = gifFrames(data)
      if f.len > 0: result = f[0].bmp
    elif data.startsWith("BM"): result = decodeBmp(data)
    elif data.startsWith("RIFF") and data.len > 12 and data[8 .. 11] == "WEBP":
      result = decodeWebp(data)
  except CatchableError, Defect:
    result = nil
  if result != nil and (result.w <= 0 or result.h <= 0): result = nil
  if result != nil: result = thumbnail(result, MaxPicture, MaxPicture)

proc dataPicture(src: string): Bitmap =
  ## A `data:image/...;base64,...` picture, decoded once.
  let key = hash(src)
  if key in dataPics: return dataPics[key]
  if dataPics.len > 200: dataPics.clear()
  result = nil
  let comma = src.find(',')
  if comma > 5 and src.len <= MaxDataUri:
    let meta = src[5 ..< comma].toLowerAscii
    var body = src[comma + 1 .. ^1]
    var bytes = ""
    if ";base64" in meta:
      var clean = newStringOfCap(body.len)
      for ch in body:
        if ch in {'A'..'Z', 'a'..'z', '0'..'9', '+', '/', '-', '_'}: clean.add ch
      while clean.len mod 4 != 0: clean.add '='
      try: bytes = base64.decode(clean)
      except ValueError: bytes = ""
    else:
      var i = 0
      while i < body.len:
        if body[i] == '%' and i + 2 < body.len and body[i + 1] in HexDigits and body[i + 2] in HexDigits:
          bytes.add char(parseHexInt(body[i + 1 .. i + 2]))
          i += 3
        else:
          bytes.add body[i]
          inc i
    result = decodePicture(bytes)
  dataPics[key] = result

proc filePicture(src, baseDir: string): Bitmap =
  ## A picture in a file next to the page (never outside `baseDir`).
  if baseDir.len == 0: return nil
  var p = src
  for c in ['?', '#']:
    let k = p.find(c)
    if k >= 0: p = p[0 ..< k]
  var dec = ""
  var i = 0
  while i < p.len:
    if p[i] == '%' and i + 2 < p.len and p[i + 1] in HexDigits and p[i + 2] in HexDigits:
      dec.add char(parseHexInt(p[i + 1 .. i + 2]))
      i += 3
    else:
      dec.add p[i]
      inc i
  if dec.len == 0 or ':' in dec or dec[0] in {'/', '\\', '~'} or '\0' in dec: return nil
  let base = normalizedPath(absolutePath(baseDir))
  let full = normalizedPath(absolutePath(baseDir / dec))
  if not full.startsWith(base & DirSep): return nil
  loadPicture(full, MaxPicture, MaxPicture)

proc picSource(baseDir: string; images: HtmlImageSource): PicSource =
  ## Where a page's pictures come from: itself (`data:`), the app, the
  ## files next to it.
  result = proc (src: string): Bitmap =
    if src.len == 0: result = nil; return
    if src.len > 5 and src[0 .. 4].toLowerAscii == "data:": result = dataPicture(src); return
    let key = baseDir & "\0" & src
    picCache.withValue(key, v):
      result = v[]; return
    var b: Bitmap = nil
    if images != nil:
      try:
        b = images(src)
      except CatchableError:
        b = nil
      if b != nil and (b.w <= 0 or b.h <= 0 or b.px.len < b.w * b.h): b = nil
    if b == nil: b = filePicture(src, baseDir)
    if picCache.len > 2000: picCache.clear()
    picCache[key] = b
    b

# ---- pages read and laid out, kept ----------------------------------------------------------------

type
  PageKey = tuple[h: Hash; n, w: int; dir: string; img: int; em: float; k: float;
                  font: int; scale: int; zoom: float]

var
  docCache: seq[tuple[h: Hash; n: int; doc: LayoutDoc]]
  pageCache: seq[tuple[key: PageKey; page: ref LayoutPage; used: int; plain: string]]
    ## (the pages laid out: `used`, the frame each was last drawn in; `plain`, its text for a screen
    ## reader once one listens)

proc docOf(html: string; h: Hash): LayoutDoc =
  for i, e in docCache:
    if e.h == h and e.n == html.len:
      if i > 0:
        let x = docCache[i]
        docCache.delete(i)
        docCache.insert(x, 0)
      return docCache[0].doc
  result = buildDoc(html)
  docCache.insert((h, html.len, result), 0)
  if docCache.len > 4: docCache.setLen(4)

proc layoutZoom(z: float): float =
  ## The zoom a page is laid out at: `z` in steps of 5% (a pinch lays it
  ## out again a step at a time, not every frame); 0 and NaN: 1.
  if not (z > 0): return 1.0
  round(clamp(z, MinPageZoom, MaxPageZoom) * 20) / 20

proc pageOfHash(html: string; h: Hash; width: int; baseDir: string; images: HtmlImageSource;
                zoom: float): ref LayoutPage =
  ## `html` (its hash `h`) laid out `width` wide at `zoom` (read, styled and
  ## laid out once; kept).
  let key: PageKey = (h, html.len, width, baseDir, imgVersion, textSize(), ui.k,
                      ord(uiFont()), pxScale, zoom)
  for e in pageCache.mitems:
    if e.key[0] == h and e.key == key:
      e.used = ui.frameNo
      return e.page
  let span = profBegin("page: lay out")     # (the frame profiler's: once a page, then kept)
  defer: profEnd("page: lay out", span)
  let d = docOf(html, h)
  result = new LayoutPage
  var pk = hash(baseDir)
  if images != nil: pk = pk !& hash(cast[int](rawProc(images))) !& hash(cast[int](rawEnv(images)))
  result[] = layoutDoc(d, width, picSource(baseDir, images), imgVersion, !$pk, zoom)
  # (0.99.46: what is on the screen is never let go of for a new one -- eight had been kept, and a
  # thread with more replies in view than that laid every one out again each frame, its selection
  # lost with the page it was in --: past eight, the least lately drawn go, not while they are few
  # and small)
  pageCache.add (key, result, ui.frameNo, "")
  var items = 0
  for e in pageCache: items += e.page.items.len
  while pageCache.len > 8 and (items > 12_000 or pageCache.len > 96):
    var old = 0
    for i in 1 ..< pageCache.len:
      if pageCache[i].used < pageCache[old].used: old = i
    if pageCache[old].used >= ui.frameNo - 1: break
    items -= pageCache[old].page.items.len
    pageCache.del old

proc plainOf(html: string; p: ref LayoutPage): lent string =
  ## (a page's text for a screen reader, made once: 0.99.46 -- it was read again each frame, a block
  ## at a time, while one listened)
  var at = 0
  for i in 0 ..< pageCache.len:
    if pageCache[i].page == p:
      at = i
      if pageCache[i].plain.len == 0: pageCache[i].plain = docOf(html, hash(html)).plainText()
      break
  pageCache[at].plain

proc pageOf(html: string; width: int; baseDir: string; images: HtmlImageSource;
            zoom = 1.0): ref LayoutPage =
  ## `html` laid out `width` wide (read, styled and laid out once; kept).
  pageOfHash(html, hash(html), width, baseDir, images, zoom)

# ---- colors -----------------------------------------------------------------------------------------

var
  adapted: Table[uint32, Color]
  adaptedFor: Color

proc dark(): bool {.inline.} =
  (int(th.field.r) * 3 + int(th.field.g) * 6 + int(th.field.b)) div 10 < 110

proc toColor(c: uint32): Color {.inline.} =
  color(uint8((c shr 16) and 255), uint8((c shr 8) and 255), uint8(c and 255))

type Use = enum forText, forBg, forLine

proc darkened(c: uint32; use: Use): Color =
  ## A page's color for a dark theme: light backgrounds made dark and dark
  ## text made light (their hue kept), as mail apps do; lines between.
  let r = float((c shr 16) and 255) / 255
  let g = float((c shr 8) and 255) / 255
  let b = float(c and 255) / 255
  let mx = max(r, max(g, b))
  let mn = min(r, min(g, b))
  let l = (mx + mn) / 2
  if (use == forBg and l <= 0.45) or (use == forText and l >= 0.55): return toColor(c)
  var hh, ss = 0.0
  let d = mx - mn
  if d > 0.0001:
    ss = if l > 0.5: d / (2 - mx - mn) else: d / (mx + mn)
    hh = if mx == r: (g - b) / d + (if g < b: 6 else: 0)
         elif mx == g: (b - r) / d + 2
         else: (r - g) / d + 4
    hh /= 6
  var nl = 1 - l
  case use
  of forBg: nl = 0.08 + nl * 0.5
  of forText: nl = max(nl, 0.62)
  of forLine: nl = clamp(nl, 0.3, 0.7)
  let q = if nl < 0.5: nl * (1 + ss) else: nl + ss - nl * ss
  let p = 2 * nl - q
  proc hue(t0: float): float =
    var t = t0
    if t < 0: t += 1
    if t > 1: t -= 1
    if t < 1/6: p + (q - p) * 6 * t
    elif t < 1/2: q
    elif t < 2/3: p + (q - p) * (2/3 - t) * 6
    else: p
  color(uint8(clamp(hue(hh + 1/3) * 255, 0, 255)), uint8(clamp(hue(hh) * 255, 0, 255)),
        uint8(clamp(hue(hh - 1/3) * 255, 0, 255)))

const quoteColors = [(60, 110, 200), (40, 140, 80), (160, 80, 160), (200, 120, 30)]

proc colorOf(c: uint32; fallback: Color; use = forText): Color =
  ## A color of the page as drawn: the theme's for the roles, the page's
  ## own (made to suit a dark theme).
  if c == 0: return fallback
  if isRole(c):
    if c >= RoleQuote and c <= RoleQuote + 3:
      let q = quoteColors[int(c - RoleQuote)]
      return if dark(): mixColor(color(uint8(q[0]), uint8(q[1]), uint8(q[2])), th.fieldText, 0.3)
             else: color(uint8(q[0]), uint8(q[1]), uint8(q[2]))
    case c
    of RoleLink: return th.link
    of RoleMark: return (if dark(): color(110, 95, 10) else: color(255, 240, 120))
    of RoleRule: return mixColor(th.fieldText, th.field, 0.6)
    of RoleFaint: return mixColor(th.fieldText, th.field, 0.92)
    of RoleHeading: return (if dark(): th.fieldText else: th.select)
    of RoleCode: return (if dark(): color(230, 200, 140) else: color(140, 30, 30))
    of RoleCodeBg: return (if dark(): color(45, 45, 45) else: color(244, 244, 238))
    else: return fallback
  if not dark(): return toColor(c)
  if adaptedFor != th.field:
    adapted.clear()
    adaptedFor = th.field
  let key = (c and 0x00FFFFFF'u32) or (uint32(ord(use)) shl 24)
  adapted.withValue(key, v):
    return v[]
  result = darkened(c, use)
  if adapted.len > 4000: adapted.clear()
  adapted[key] = result

# ---- drawing --------------------------------------------------------------------------------------

type
  SelPos = tuple[item, off: int]
  ViewState = object
    page: int                  ## the page (its serial) the selection is of
    seen: int                  ## the frame it was last drawn in
    a, b: SelPos               ## the selection's ends (item -1: none)
    anchor: SelPos             ## where the mouse went down
    dragging, moved: bool
    word: bool                 ## a double click chose a word
    touch: bool                ## a finger made it: its handles shown (0.99.43)
    pressX, pressY: int
    zoom: float                ## the zoom the page is laid out at (0: none yet)
    w: int                     ## ... its width
    src: Hash                  ## ... and which page
    toldA, toldB: SelPos       ## the choice `HtmlEvent.selection` last told (0.99.46)

var views: Table[Id, ViewState]

proc noSel(): SelPos = (-1, 0)

proc lessEq(a, b: SelPos): bool = a.item < b.item or (a.item == b.item and a.off <= b.off)

proc ordered(v: ViewState): (SelPos, SelPos) =
  if lessEq(v.a, v.b): (v.a, v.b) else: (v.b, v.a)

proc runeEnd(s: string; start, n: int): int =
  result = start
  var k = 0
  while result < s.len and k < n:
    result += max(1, runeLenAt(s, result))
    inc k

proc offsetAt(d: DItem; px: int): int =
  ## The byte of text item `d` nearest `px` pixels from its left.
  let s = d.text
  var rel = px - int(d.x)
  if d.ts.rtl: rel = int(d.w) - rel
  if rel <= 0: return 0
  if rel >= int(d.w): return s.len
  var lo = 0
  var hi = s.runeLen
  while lo < hi:
    let mid = (lo + hi + 1) div 2
    let w = textWidth(s[0 ..< runeEnd(s, 0, mid)], d.ts)
    if w <= rel: lo = mid else: hi = mid - 1
  # (the nearer edge of the letter)
  let a = runeEnd(s, 0, lo)
  if a < s.len:
    let wa = textWidth(s[0 ..< a], d.ts)
    let b = runeEnd(s, a, 1)
    let wb = textWidth(s[0 ..< b], d.ts)
    if rel - wa > wb - rel: return b
  a

proc hitText(p: ref LayoutPage; px, py: int): SelPos =
  ## The text position nearest a point of the page.
  var best = -1
  var bestScore = high(int)
  for i, d in p.items:
    if d.kind != dkText: continue
    let dy = if py < d.y: int(d.y) - py
             elif py >= d.y + d.h: py - int(d.y + d.h) + 1
             else: 0
    let dx = if px < d.x: int(d.x) - px
             elif px >= d.x + d.w: px - int(d.x + d.w) + 1
             else: 0
    let score = dy * 100_000 + dx
    if score < bestScore or (score == bestScore and dy == 0):
      if score < bestScore:
        bestScore = score
        best = i
  if best < 0: return noSel()
  (best, offsetAt(p.items[best], px))

proc sepText(s: int8): string =
  case s
  of 1: " "
  of 2: "\t"
  of 3: "\n"
  of 4: "\n\n"
  else: ""

proc pieceText(d: DItem): string =
  if d.kind == dkMarker:
    if d.text.len > 0: d.text else: "-"
  else: d.text

proc textBetween(p: ref LayoutPage; a, b: SelPos): string =
  ## The text from `a` to `b`, as it reads (line breaks, tabs between cells).
  if a.item < 0 or b.item < 0: return ""
  var first = true
  for i in a.item .. min(b.item, p.items.high):
    let d = p.items[i]
    if d.kind notin {dkText, dkMarker}: continue
    let t = pieceText(d)
    let s0 = if i == a.item and d.kind == dkText: clamp(a.off, 0, t.len) else: 0
    let s1 = if i == b.item and d.kind == dkText: clamp(b.off, 0, t.len) else: t.len
    if not first: result.add sepText(d.sep)
    first = false
    if s1 > s0: result.add t[s0 ..< s1]

proc allText(p: ref LayoutPage): string =
  var last = -1
  for i in countdown(p.items.high, 0):
    if p.items[i].kind == dkText:
      last = i
      break
  if last < 0: return ""
  textBetween(p, (0, 0), (last, p.items[last].text.len))

proc textMark(p: ref LayoutPage; pos: SelPos): int =
  ## Where `pos` is in the page's text, counted in letters that are not
  ## spaces: the same place at any width and zoom.
  if pos.item < 0: return -1
  for i in 0 ..< min(pos.item, p.items.len):
    if p.items[i].kind == dkText:
      for c in p.items[i].text:
        if c != ' ': inc result
  if pos.item < p.items.len and p.items[pos.item].kind == dkText:
    let t = p.items[pos.item].text
    for k in 0 ..< clamp(pos.off, 0, t.len):
      if t[k] != ' ': inc result

proc posOfMark(p: ref LayoutPage; mark: int; after = true): SelPos =
  ## The text position `textMark` counted to; between two pieces of text,
  ## the start of the second (`after`) or the end of the first.
  if mark < 0: return noSel()
  var left = mark
  var last = -1
  for i, d in p.items:
    if d.kind != dkText: continue
    last = i
    var n = 0
    for c in d.text:
      if c != ' ': inc n
    if left < n or left == n and n > 0 and not after:
      var k = 0
      var seen = 0
      while k < d.text.len and seen < left:
        if d.text[k] != ' ': inc seen
        inc k
      return (i, k)
    left -= n
  if last < 0: noSel() else: (last, p.items[last].text.len)

const zoomSteps = [0.5, 0.67, 0.75, 0.8, 0.9, 1.0, 1.1, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0]

proc htmlZoomStep*(z: float; up: bool): float =
  ## The zoom after `z` one step up or down, as the view's keys and wheel
  ## step (50% .. 300%, as browsers do) -- for an app's View > Zoom In.
  ## Up from 1, steps at which the UI's text would be no taller (its line
  ## height rounds to the same pixels) are passed over.
  if up:
    let now = lineHeight(style(size = z))
    for s in zoomSteps:
      if s > z + 0.01 and (z < 0.99 or lineHeight(style(size = s)) > now or s == zoomSteps[^1]):
        return s
    zoomSteps[^1]
  else:
    for i in countdown(zoomSteps.high, 0):
      if zoomSteps[i] < z - 0.01: return zoomSteps[i]
    zoomSteps[0]

proc drawBox(d: DItem; r: Rect) =
  ## A block's background and borders.
  let bgc = if d.color != 0: colorOf(d.color, th.field, forBg) else: Color()
  let uniform = d.bw[0] == d.bw[1] and d.bw[1] == d.bw[2] and d.bw[2] == d.bw[3] and
                d.bc[0] == d.bc[1] and d.bc[1] == d.bc[2] and d.bc[2] == d.bc[3]
  if d.radius > 0 and d.color != 0:
    let rad = float(min(int(d.radius), min(r.w, r.h) div 2))
    if uniform and d.bw[0] > 0:
      roundRect(r, rad, colorOf(d.bc[0], th.fieldText, forLine))
      let t = int(d.bw[0])
      roundRect(rect(r.x + t, r.y + t, r.w - 2 * t, r.h - 2 * t), max(0.0, rad - float(t)), bgc)
    else:
      roundRect(r, rad, bgc)
    if uniform: return
  elif d.color != 0:
    fill(r, bgc)
  for side in 0 .. 3:
    let t = int(d.bw[side])
    if t <= 0: continue
    var c = colorOf(d.bc[side], th.fieldText, forLine)
    # (inset, outset: the 3D look of old tables)
    if d.bs[side] in {3'u8, 4'u8}:
      let lit = (d.bs[side] == 4) == (side in {0, 3})
      c = if lit: mixColor(c, th.field, 0.55) else: mixColor(c, th.fieldText, 0.2)
    let er = case side
      of 0: rect(r.x, r.y, r.w, t)
      of 1: rect(r.x + r.w - t, r.y, t, r.h)
      of 2: rect(r.x, r.y + r.h - t, r.w, t)
      else: rect(r.x, r.y, t, r.h)
    if d.bs[side] == 2 and (er.w > 3 * t or er.h > 3 * t):
      # dashed, dotted
      let step = max(2, 3 * t)
      if er.w >= er.h:
        var x = er.x
        while x < er.x + er.w:
          fill(rect(x, er.y, min(2 * t, er.x + er.w - x), er.h), c)
          x += step
      else:
        var y = er.y
        while y < er.y + er.h:
          fill(rect(er.x, y, er.w, min(2 * t, er.y + er.h - y)), c)
          y += step
    else:
      fill(er, c)

proc drawMissing(d: DItem; r: Rect) =
  ## A picture that is not there: a light box, its alt text in it.
  fill(r, colorOf(RoleFaint, th.field))
  box(r, mixColor(th.fieldText, th.field, 0.75))
  if d.text.len > 0 and r.w > 12 and r.h > 8:
    pushClip(intersect(clipRect(), inset(r, 2)))
    let lh = lineHeight(d.ts)
    text(r.x + 4, r.y + max(2, (min(r.h, lh + 6) - lh) div 2), d.text, mixColor(th.fieldText, th.field, 0.4), d.ts)
    popClip()

proc drawMarker(d: DItem; r: Rect; fg: Color) =
  if d.text.len > 0:
    text(r.x, r.y, d.text, fg, d.ts)
    return
  let s = float(r.w)
  case d.mk
  of lsCircle: ring(float(r.x) + s / 2, float(r.y) + s / 2, s / 2, max(1.0, s / 5), fg)
  of lsSquare: fill(r, fg)
  else: disc(float(r.x) + s / 2, float(r.y) + s / 2, s / 2, fg)

proc wordOf(p: ref LayoutPage; at: SelPos): (SelPos, SelPos) =
  ## (the word at a text position: its start and its end)
  let t = p.items[at.item].text
  var a = clamp(at.off, 0, t.len)
  var b = a
  while a > 0 and t[a - 1] != ' ': dec a
  while b < t.len and t[b] != ' ': inc b
  ((at.item, a), (at.item, b))

proc selectAllOf(p: ref LayoutPage; v: var ViewState) =
  ## (all the page's text chosen: Ctrl+A, Select all)
  var first, last = -1
  for i, d in p.items:
    if d.kind in {dkText, dkMarker}:
      if first < 0: first = i
      last = i
  if first >= 0:
    v.a = (first, 0)
    v.b = (last, p.items[last].text.len)

proc hasSel(v: ViewState): bool = v.a.item >= 0 and v.b.item >= 0 and v.a != v.b

proc selectedText(p: ref LayoutPage; v: ViewState): string =
  if v.hasSel:
    let (a, b) = v.ordered
    result = textBetween(p, a, b)

proc selFoot(p: ref LayoutPage; at: SelPos; ox, oy: int): Point =
  ## (where a selection's end stands on the screen: the foot of its line)
  let d = addr p.items[at.item]
  let o = clamp(at.off, 0, d.text.len)
  let w = if o >= d.text.len: int(d.w) else: textWidth(d.text[0 ..< o], d.ts)
  point((if d.ts.rtl: int(d.x + d.w) - w else: int(d.x) + w) + ox, int(d.y + d.h) + oy)

var blockSel: Id
  ## (0.99.43: the selectable `htmlBlock` whose selection shows -- one at a time in a page)

var htmlGrip: tuple[id: Id; fixed: SelPos; dy: int]
  ## (a finger dragging an end of a page's selection by its handle: the view, the end that stays,
  ## how far above the finger the line's middle is)

proc gripsOf(p: ref LayoutPage; v: ViewState; ox, oy: int): array[2, tuple[at: Point; r: Rect; lh: int]] =
  ## (a finger's selection's handles: a dot above its start, below its end -- as a text box's)
  let (a, b) = v.ordered
  let gripR = dp(5)
  let t = dp(40)
  for e, at in [a, b]:
    let q = selFoot(p, at, ox, oy)
    let lh = int(p.items[at.item].h)
    let dotY = if e == 0: q.y - lh - gripR else: q.y + gripR
    result[e] = (q, rect(q.x - t div 2, dotY - t div 2, t, t), lh)

proc gripSeen(g: tuple[at: Point; r: Rect; lh: int]; area: Rect): bool =
  ## (a handle whose end is in sight: scrolled away, it is not there)
  let c = intersect(area, clipRect())
  g.at.x >= c.x - 1 and g.at.x <= c.x + c.w + 1 and g.at.y >= c.y and g.at.y - g.lh <= c.y + c.h

proc touchSelectPress(id: Id; p: ref LayoutPage; v: var ViewState; area: Rect; ox, oy: int): bool =
  ## (0.99.43, before the view takes the press: a handle of a finger's selection pressed or
  ## dragged -- that end moves, the other stays, the page under it does not scroll. True while
  ## a handle is held)
  if v.hasSel and v.touch and canInput():
    let g = gripsOf(p, v, ox, oy)
    let (a, b) = v.ordered
    for e in 0 .. 1:
      if gripSeen(g[e], area) and takePressIn(g[e].r):
        htmlGrip = (id, (if e == 0: b else: a), ui.my - (g[e].at.y - g[e].lh div 2))
        ui.active = id + 13
  if htmlGrip.id == id and ui.active == id + 13:
    ui.dragsActive = true
    if ui.mouseDown:
      let at = hitText(p, ui.mx - ox, ui.my - htmlGrip.dy - oy)
      if at.item >= 0 and at != v.b:
        v.a = htmlGrip.fixed
        v.b = at
        ui.redraw = true
      return true
    ui.active = 0
    htmlGrip.id = 0

proc touchSelectDraw(p: ref LayoutPage; v: var ViewState; area: Rect; ox, oy: int) =
  ## (0.99.43, after the page is drawn, as it reads: a finger held on a word chooses it, as
  ## phones do; the handles drawn)
  if canInput() and ui.rpressed and finger() and longPressed() and mouseIn(area):
    let at = hitText(p, ui.mx - ox, ui.my - oy)
    if at.item >= 0:
      (v.a, v.b) = wordOf(p, at)
      v.anchor = v.a
      v.touch = true
      ui.redraw = true
  if v.hasSel and v.touch and ui.touch:
    let g = gripsOf(p, v, ox, oy)
    pushLayer(min(layer() + 1, LayerTip))       # (the dots reach out of the page)
    let gripR = dp(5)
    let bw = max(2, dp(2))
    for e in 0 .. 1:
      if not gripSeen(g[e], area): continue
      hitOnTop(0, g[e].r)
      let q = g[e].at
      fill(rect(q.x - bw div 2, q.y - g[e].lh, bw, g[e].lh), th.select)
      let cy = if e == 0: q.y - g[e].lh - gripR + 1 else: q.y + gripR - 1
      disc(float(q.x), float(cy), float(gripR), th.select)
    popLayer()

proc selectionRect(p: ref LayoutPage; v: ViewState; ox, oy: int): Rect =
  ## (0.99.46: the box round the chosen words' lines on the screen)
  let (a, b) = v.ordered
  var x0, y0 = high(int)
  var x1, y1 = low(int)
  for i in a.item .. b.item:
    template d: untyped = p.items[i]
    if d.kind notin {dkText, dkMarker}: continue
    x0 = min(x0, int(d.x) + ox)
    y0 = min(y0, int(d.y) + oy)
    x1 = max(x1, int(d.x + d.w) + ox)
    y1 = max(y1, int(d.y + d.h) + oy)
  if x1 > x0 and y1 > y0: rect(x0, y0, x1 - x0, y1 - y0) else: rect(ui.mx, ui.my, 1, 1)

proc selectionMenu(id: Id; p: ref LayoutPage; v: var ViewState; area: Rect; ox, oy: int;
                   menu: openArray[string]; block1 = false): int =
  ## (0.99.43: the menu of a right click or a long press -- Copy, Select all, Share; 0.99.46: the
  ## app's own items, `menu`, before them: which was picked, -1 none. 0.99.47: a right click on a
  ## block of a page (`block1`) with none of its words chosen is what it lies on's -- its row's
  ## menu --: this one had only Select all to offer)
  result = -1
  # (its name made only when a menu is open: a frame takes no memory)
  template menuKey: string = "html-menu:" & $uint32(id)
  if canInput() and ui.rpressed and mouseIn(area) and (v.hasSel or not block1 or (finger() and longPressed())):
    if finger() and longPressed() and v.hasSel:
      # (0.99.46: over the words chosen, or under their last line and its handle: it had opened over
      # them and hid it, Jamra)
      let k = intersect(selectionRect(p, v, ox, oy), clipRect())
      let g = dp(14)
      openPopupMenuBeside(menuKey, rect(k.x, k.y - g, k.w, k.h + 2 * g), 3 + menu.len)
    else: openPopupMenu(menuKey, ui.mx, ui.my)
    ui.rpressed = false             # (the press is the words': not the row's they are on, 0.99.46)
  if ui.popup != 0 and beginPopupMenuFor(menuKey):
    let some = v.hasSel
    for i, m in menu:
      if menuItem(m, enabled = some): result = i
    if menu.len > 0: menuSeparator()
    if menuItem("&Copy", "Ctrl+C", enabled = some): putClipboardText(selectedText(p, v))
    if menuItem("Select &all", "Ctrl+A"):
      selectAllOf(p, v)
      v.touch = finger()
    # (Share on a touch screen, where the app has `retroui/system`'s: `shareTextHook`)
    if ui.touch and shareTextHook != nil and menuItem("&Share", enabled = some):
      discard shareTextHook(selectedText(p, v))
    endMenu()

proc drawPage(p: ref LayoutPage; ox, oy: int; clip: Rect; v: ptr ViewState; canClick: bool;
              hoverLink: var int; overText: var bool) =
  ## The page with its top left at `ox`, `oy`; only what is in `clip`.
  let mp = point(ui.mx, ui.my)
  let fg = th.fieldText
  var sa, sb: SelPos = noSel()
  if v != nil and v.a.item >= 0 and v.b.item >= 0 and v.a != v.b:
    (sa, sb) = v[].ordered
  let top = clip.y - oy
  let bottom = clip.y + clip.h - oy
  for i in 0 ..< p.items.len:
    let d = addr p.items[i]
    if d.y > bottom or d.y + d.h < top: continue
    let r = rect(int(d.x) + ox, int(d.y) + oy, int(d.w), int(d.h))
    if canClick and d.link >= 0 and r.contains(mp): hoverLink = int(d.link)
    if d.link >= 0 and d.link < p.links.len: noteLink(r, p.links[d.link])
    case d.kind
    of dkBox: drawBox(d[], r)
    of dkText:
      if canClick and r.contains(mp): overText = true
      let c = colorOf(d.color, fg)
      if sa.item >= 0 and i >= sa.item and i <= sb.item:
        let a = if i == sa.item: sa.off else: 0
        let b = if i == sb.item: sb.off else: d.text.len
        if b > a:
          let wa = textWidth(d.text[0 ..< a], d.ts)
          let wb = if b >= d.text.len: int(d.w) else: textWidth(d.text[0 ..< b], d.ts)
          let sr = if d.ts.rtl: rect(r.x + r.w - wb, r.y, wb - wa, r.h)
                   else: rect(r.x + wa, r.y, wb - wa, r.h)
          fill(sr, th.select)
          let j = i + 1
          if b >= d.text.len and j < p.items.len and (j < sb.item or (j == sb.item and sb.off > 0)) and
             p.items[j].kind == dkText:
            # (0.99.45, Jamra: one band a line -- the space to the next word on it chosen too, not
            # a gap at each)
            let n = addr p.items[j]
            let lo = max(d.y + d.h, n.y + n.h)
            if n.sep < 3 and abs((n.y + n.h) - (d.y + d.h)) <= max(d.h, n.h) div 2:
              let top = min(d.y, n.y)
              let gx0 = if d.ts.rtl: int(n.x + n.w) + ox else: r.x + r.w
              let gx1 = if d.ts.rtl: r.x else: int(n.x) + ox
              if gx1 > gx0: fill(rect(gx0, int(top) + oy, gx1 - gx0, int(lo - top)), th.select)
          text(r.x, r.y, d.text, c, d.ts)
          pushClip(intersect(clipRect(), sr))
          text(r.x, r.y, d.text, th.selectText, d.ts)
          popClip()
          continue
      text(r.x, r.y, d.text, c, d.ts)
    of dkImage:
      if d.pic != nil: drawBitmap(r, d.pic)
    of dkMissing: drawMissing(d[], r)
    of dkMarker: drawMarker(d[], r, colorOf(d.color, fg))
    of dkAnchor, dkLinkArea: discard

# ---- the widgets ------------------------------------------------------------------------------------

type HtmlEvent* = object
  ## What happened in an `htmlView` this frame.
  link*: string        ## a link clicked (its address as the page has it), or ""
  hover*: string       ## the link under the pointer, or ""
  wantedImages*: seq[string]
    ## pictures the page has that it got no picture for (not `data:`): for
    ## the app to fetch, then call `htmlImagesChanged`
  selected*: bool      ## (0.99.46) words of it are chosen now (`htmlView`, a selectable `htmlBlock`)
  selection*: string   ## (0.99.46) the words chosen: given in the frame an item of the app's was
                       ## picked (`picked`) and in the one the choice changed, else "" -- all of it
                       ## at any time: `htmlSelection()`
  picked*: int         ## (0.99.46) which of the app's own items (`menu`) was picked in the menu of
                       ## the words chosen, -1 none

var chosenIn: tuple[id: Id; page: ref LayoutPage]
  ## (0.99.46: the view whose words were chosen last, and its page: `htmlSelection`)

proc htmlSelection*(): string =
  ## (0.99.46) The words chosen now in the `htmlView` or the selectable `htmlBlock` that has a
  ## selection, "" none: what a key of the app's own (Reply with quote) takes.
  if chosenIn.page == nil: return ""
  let v = views.getOrDefault(chosenIn.id)
  if v.page == chosenIn.page.serial: result = selectedText(chosenIn.page, v)

proc tellSelection(ev: var HtmlEvent; id: Id; p: ref LayoutPage; v: var ViewState) =
  ## (the choice as the app is told it: its words when it changed -- the press let go -- or when an
  ## item of the app's was picked for it)
  ev.selected = v.hasSel
  if ev.selected: chosenIn = (id, p)
  elif chosenIn.id == id: chosenIn.page = nil
  if ev.picked >= 0: ev.selection = selectedText(p, v)
  elif not ui.mouseDown and (v.toldA != v.a or v.toldB != v.b):
    if ev.selected: ev.selection = selectedText(p, v)
    (v.toldA, v.toldB) = (v.a, v.b)

proc htmlView*(html: string; baseDir = ""; height = -1; key = ""; images: HtmlImageSource = nil;
               padding = -1; zoom: ptr float = nil; menu: openArray[string] = []): HtmlEvent {.discardable.} =
  ## HTML in a framed view that scrolls (wheel, finger, scroll bar, arrows,
  ## Page keys, Space, Home, End). Returns the link clicked (links to
  ## "#a-name" scroll there themselves) and the one under the pointer.
  ## Text is selected with the mouse (a double click: a word), Ctrl+C
  ## copies it (or all of it), Ctrl+A selects all; (0.99.46) the event says so (`selected`, its
  ## words in `selection` as the choice changes), and `menu` puts the app's own items in the menu of
  ## the words chosen -- "Reply with quote" --, `picked` the one chosen. Pictures: `data:` ones
  ## from the page, others from `images` or files in `baseDir`; those it
  ## has none for are in `wantedImages`. `padding` (pixels, -1: a
  ## comfortable default) is room around the page. `key` tells several
  ## views apart (each keeps where it is scrolled to).
  ##
  ## `zoom`: the page's size, text and all (1.0 normal, 0.5 .. 3.0; 0: 1).
  ## When given, Ctrl+wheel and two fingers pinching over the view, and
  ## Ctrl+plus, minus and 0 (the view focused or under the pointer) change
  ## it; the app keeps it (in its settings), and may change it itself
  ## (View > Zoom). The page is laid out again at the new size, with the
  ## lines under the pointer (or at the top) kept where they were. A page
  ## wider than the view (zoomed in far) scrolls sideways too: Shift+wheel,
  ## a finger, the bar at the bottom, Left and Right.
  let r = place(0, if height < 0: fillH() else: height, fill = true)
  result.picked = -1
  let id = makeId(fnv(key, static(fnv("htmlview"))))   # (idOf of them glued, not glued: 0.99.16)
  var st = state(id)
  var hit = interact(id, r)
  let pad = if padding < 0: dp(12) else: dp(padding)
  var inner = rect(r.x + 1, r.y + 1, r.w - SbW - 1, r.h - 2)
  let pw = max(40, inner.w - 2 * pad)
  # the zoom: Ctrl+wheel, a pinch, Ctrl+plus/minus/0
  var anchor = point(inner.x, inner.y)          # (what stays where it is when it changes)
  if zoom != nil:
    var z = if zoom[] > 0: clamp(zoom[], MinPageZoom, MaxPageZoom) else: 1.0
    if canInput():
      if ui.wheel != 0 and not ui.wheelUsed and CtrlPressed in ui.mods and mouseIn(r):
        ui.wheelUsed = true
        for _ in 1 .. min(abs(ui.wheel), 4): z = htmlZoomStep(z, ui.wheel > 0)
        anchor = point(ui.mx, ui.my)
      if ui.pinch != 1 and ui.pinch > 0 and r.contains(point(ui.pinchX, ui.pinchY)):
        z = clamp(z * ui.pinch, MinPageZoom, MaxPageZoom)
        anchor = point(ui.pinchX, ui.pinchY)
        ui.pinch = 1                            # (taken: one view zooms)
      if CtrlPressed in ui.mods and not ui.keyUsed and (hit.focused or mouseIn(r)):
        case ui.key
        of KeyPlus, KeyEqual: z = htmlZoomStep(z, true); ui.keyUsed = true
        of KeyMinus: z = htmlZoomStep(z, false); ui.keyUsed = true
        of Key0: z = 1.0; ui.keyUsed = true
        else: discard
    if z != zoom[]:
      zoom[] = z
      ui.redraw = true                          # (what shows the zoom shows the new one)
  let zl = if zoom != nil: layoutZoom(zoom[]) else: 1.0
  let h = hash(html)
  let src = h !& html.len
  let page = pageOfHash(html, h, pw, baseDir, images, zl)
  var v = views.getOrDefault(id)
  if v.page != page.serial:
    if v.zoom > 0 and v.zoom != zl and v.w == pw and v.src == src:
      # the same page at another zoom: the same text where it was, the
      # selection kept
      let old = pageOfHash(html, h, pw, baseDir, images, v.zoom)
      let ay = clamp(anchor.y, inner.y, inner.y + inner.h)
      let oldY = ay - (inner.y + pad) + st.scrollY
      let at = hitText(old, anchor.x - inner.x - pad + st.scrollX, oldY)
      let np = if at.item >= 0: posOfMark(page, textMark(old, at)) else: noSel()
      if np.item >= 0:
        let into = float(oldY - old.items[at.item].y) * zl / v.zoom
        st.scrollY = max(0, page.items[np.item].y + int(round(into)) - (ay - inner.y - pad))
      else:                                     # (no text: as far down, in proportion)
        st.scrollY = int(float(st.scrollY) * float(page.height) / float(max(1, old.height)))
      st.scrollX = int(float(st.scrollX) * zl / v.zoom)
      scrollStop(id)
      scrollStop(id + 3)
      if v.a.item >= 0 and v.b.item >= 0:
        # (a selection's start: where the text after it starts; its end:
        # where the text before it ends)
        let ma = textMark(old, v.a)
        let mb = textMark(old, v.b)
        let mn = textMark(old, v.anchor)
        v.a = posOfMark(page, ma, after = ma <= mb)
        v.b = posOfMark(page, mb, after = mb < ma or ma == mb)
        v.anchor = posOfMark(page, mn, after = mn <= min(ma, mb) or ma == mb)
      v.page = page.serial
      v.dragging = false
    else:
      v = ViewState(page: page.serial, a: noSel(), b: noSel(), anchor: noSel(), toldA: noSel(), toldB: noSel())
  v.zoom = zl
  v.w = pw
  v.src = src
  v.seen = ui.frameNo
  if views.len > 64:
    # (views not drawn for a while forget their selection)
    var old: seq[Id]
    for k, e in views:
      if ui.frameNo - e.seen > 600: old.add k
    for k in old: views.del k
  # (a page wider than the view -- zoomed in, mostly -- scrolls sideways too)
  let maxX = max(0, page.right - pw)
  if maxX > 0: inner.h -= SbW
  let maxY = max(0, page.height + 2 * pad - inner.h)
  var y = clamp(st.scrollY, 0, maxY)
  var x = clamp(st.scrollX, 0, maxX)
  scrollWheel(id, y, maxY, r, 3 * FontH)
  if maxX > 0:
    scrollWheel(id + 3, x, maxX, r, 3 * FontH, sideways = true)
    scrollPanXY(id, y, maxY, id + 3, x, maxX, r)
  else:
    scrollPan(id, y, maxY, r)
  if hit.focused and canInput():
    let ctrl = CtrlPressed in ui.mods
    case ui.key
    of KeyLeft, KeyRight:
      if maxX > 0 and not ctrl:
        scrollBy(id + 3, x, (if ui.key == KeyLeft: -3 else: 3) * FontH, maxX)
        ui.keyUsed = true
    of KeyUp: scrollBy(id, y, -FontH, maxY); ui.keyUsed = true
    of KeyDown: scrollBy(id, y, FontH, maxY); ui.keyUsed = true
    of KeyPageUp: scrollBy(id, y, -(inner.h - FontH), maxY); ui.keyUsed = true
    of KeyPageDown, KeySpace:
      scrollBy(id, y, (if ShiftPressed in ui.mods and ui.key == KeySpace: -1 else: 1) *
                      (inner.h - FontH), maxY)
      ui.keyUsed = true
    of KeyHome: scrollTo(id, y, 0, maxY); ui.keyUsed = true
    of KeyEnd: scrollTo(id, y, maxY, maxY); ui.keyUsed = true
    of KeyC:
      if ctrl:
        putClipboardText(if v.hasSel: selectedText(page, v) else: allText(page))
        ui.keyUsed = true
    of KeyA:
      if ctrl:
        selectAllOf(page, v)
        ui.keyUsed = true
    else: discard
  # the mouse: a click (a link), a drag (a selection) -- on the page as it
  # reads (a right-to-left interface does not mirror it)
  let ox = inner.x + pad - x
  let oyOf = proc (y: int): int = inner.y + pad - y
  beginKeepSides(inner)
  let overContent = canInput() and mouseIn(inner)
  discard touchSelectPress(id, page, v, inner, ox, oyOf(y))
  if finger() and hit.clicked and v.touch:
    v.a = noSel()                               # (a tap lets a finger's selection go)
    v.b = noSel()
  if overContent and ui.pressed and not finger() and ui.active == id:
    v.dragging = true
    v.moved = false
    v.word = false
    v.touch = false
    v.pressX = ui.mx
    v.pressY = ui.my
    v.anchor = hitText(page, ui.mx - ox, ui.my - oyOf(y))
    if ShiftPressed in ui.mods and v.a.item >= 0:
      v.b = v.anchor
      v.anchor = v.a
      v.moved = true
    elif ui.clicks >= 2 and v.anchor.item >= 0:
      # a word
      (v.a, v.b) = wordOf(page, v.anchor)
      v.anchor = v.a
      v.moved = true
      v.word = true
      markDouble(id)
    else:
      v.a = noSel()
      v.b = noSel()
  if v.dragging and (ui.mouseDown or ui.released) and not finger():
    let far = abs(ui.mx - v.pressX) > 3 or abs(ui.my - v.pressY) > 3
    if far: v.moved = true
    if v.moved and v.anchor.item >= 0 and (far or not v.word):
      # past the top or bottom: it scrolls
      if ui.my < inner.y: scrollTo(id, y, y - max(4, (inner.y - ui.my) div 2), maxY)
      elif ui.my > inner.y + inner.h:
        scrollTo(id, y, y + max(4, (ui.my - inner.y - inner.h) div 2), maxY)
      if ui.my < inner.y or ui.my > inner.y + inner.h: wakeIn(30)
      let mx = clamp(ui.mx, inner.x, inner.x + inner.w)
      let my = clamp(ui.my, inner.y, inner.y + inner.h)
      v.a = v.anchor
      v.b = hitText(page, mx - ox, my - oyOf(y))
  endKeepSides()
  scrollTick(id, y, maxY)
  y = clamp(y, 0, maxY)
  if maxX > 0:
    scrollTick(id + 3, x, maxX)
    x = clamp(x, 0, maxX)
  let pageBack = colorOf(page.bg, th.field, forBg)
  let face = if glassLook(): beginView(r, pageBack) else: ViewFace()   # (under its scroll bars)
  scrollBarFor(id + 9, id, rect(r.x + r.w - SbW, r.y, SbW, r.h - (if maxX > 0: SbW else: 0)), true,
               y, maxY, max(FontH, inner.h - FontH), FontH)
  if maxX > 0:
    scrollBarFor(id + 10, id + 3, rect(r.x, r.y + r.h - SbW, r.w - SbW, SbW), false, x,
                 maxX, max(FontH, inner.w - FontH), FontH)
    fill(rect(r.x + r.w - SbW, r.y + r.h - SbW, SbW, SbW), th.face)
  if not glassLook():
    fill(inner, pageBack)
    fieldFrame(r)
  pushClip(inner)
  var hoverLink = -1
  var overText = false
  beginKeepSides(inner)
  drawPage(page, ox, oyOf(y), inner, addr v, overContent, hoverLink, overText)
  endKeepSides()
  popClip()
  endView(face)
  beginKeepSides(inner)
  touchSelectDraw(page, v, inner, ox, oyOf(y))
  endKeepSides()
  result.picked = selectionMenu(id, page, v, inner, ox, oyOf(y), menu)
  tellSelection(result, id, page, v)
  if hit.focused: dots(inset(r, 1), th.text)
  if hoverLink >= 0 and hoverLink < page.links.len:
    result.hover = page.links[hoverLink]
    ui.cursor = curHand
  elif overText and canHover(): ui.cursor = curIbeam
  if hit.clicked and not v.moved and hoverLink >= 0 and hoverLink < page.links.len:
    result.link = page.links[hoverLink]
  if ui.released or not ui.mouseDown: v.dragging = false
  if result.link.startsWith("#"):
    let a = page.anchors.getOrDefault(result.link[1 .. ^1], -1)
    if a >= 0: scrollTo(id, y, a, maxY)          # (it glides there)
    result.link = ""
  result.wantedImages = page.wanted
  if y != st.scrollY or x != st.scrollX:
    st.scrollY = y
    st.scrollX = x
    ui.redraw = true
  state(id) = st
  views[id] = v
  if accessOn:
    accessNode(arTextArea, value = plainOf(html, page), id = id, r = r,
               states = {asReadOnly, asMultiLine})
  ui.lastId = id
  ui.lastRect = r

proc htmlView*(html: string; zoom: var float; baseDir = ""; height = -1; key = "";
               images: HtmlImageSource = nil; padding = -1; menu: openArray[string] = []): HtmlEvent {.discardable.} =
  ## `htmlView` that zooms, its zoom in `zoom` (the app's to keep):
  ## `htmlView(body, settings.mailZoom, key = "mail")`.
  htmlView(html, baseDir, height, key, images, padding, addr zoom, menu)

proc htmlBlock*(html: string; baseDir = ""; w = 0; images: HtmlImageSource = nil;
                zoom = 1.0; selectable = false; key = ""; menu: openArray[string] = []): HtmlEvent {.discardable.} =
  ## HTML flowing in the layout at its natural height (in a page that
  ## scrolls, a card, a dialog). Pictures as in `htmlView`; `zoom` as
  ## there (1.0 normal, 0.5 .. 3.0), set by the app.
  ##
  ## (0.99.43) `selectable`: its text is chosen as `htmlView`'s -- dragged over with the mouse,
  ## a word by a double click, Ctrl+C and Ctrl+A --, and by a finger: held on a word, then the
  ## handles at its ends dragged; a right click or a long press has Copy, Select all and Share
  ## (on a touch screen, with `retroui/system` imported). (0.99.47) A right click with nothing of it
  ## chosen is left to what the text lies on: a row's own menu (`feedRow`'s, `takeHold`).
  ## (0.99.46) `selected`, `selection` and `picked` of the event say what is chosen and which of the
  ## app's own items (`menu`) was picked for it:
  ##
  ## .. code-block:: nim
  ##   let e = htmlBlock(reply.html, selectable = true, menu = ["Reply with quote", "Search"])
  ##   if e.picked == 0: quote(e.selection)
  ##
  ## One selection at a time in a page: choosing in another block lets this one's go. `key`
  ## tells apart blocks whose HTML is as long and as tall (the same reply twice).
  result.picked = -1
  let width = if w > 0: w else: available()
  let page = pageOf(html, max(20, width), baseDir, images, layoutZoom(zoom))
  let r = place(width, page.height)
  let id = if key.len > 0: makeId(fnv(key, static(fnv("htmlblock"))))
           else: makeId(fnv(html.len, fnv(width, fnv(page.height, static(fnv("htmlblock"))))))
  let clip = intersect(r, clipRect())
  # (a selection kept for the block that has it alone: a page of a thousand replies keeps one)
  var v = ViewState(page: page.serial, a: noSel(), b: noSel(), anchor: noSel(), toldA: noSel(), toldB: noSel())
  if selectable and blockSel == id:
    let was = views.getOrDefault(id)
    if was.page == page.serial: v = was
    beginKeepSides(r)
    discard touchSelectPress(id, page, v, clip, r.x, r.y)
    endKeepSides()
  let chose = v.hasSel
  # (0.99.45: a block with nothing to click -- no links, not selectable -- takes no press: what it
  # lies on does, a feed's row)
  let hit = if selectable or page.links.len > 0: interact(id, r, focusable = false) else: Hit()
  if selectable:
    beginKeepSides(r)
    if canInput() and mouseIn(clip):
      if ui.pressed and not finger() and ui.active == id:
        # (the mouse: a word by a double click, a drag over the text; the focus left where it
        # was goes, so Ctrl+C copies this)
        if blockSel != 0 and blockSel != id: views.del blockSel
        blockSel = id
        ui.focus = 0
        v.dragging = true
        v.moved = false
        v.word = false
        v.touch = false
        v.pressX = ui.mx
        v.pressY = ui.my
        v.anchor = hitText(page, ui.mx - r.x, ui.my - r.y)
        if ShiftPressed in ui.mods and v.a.item >= 0:
          v.b = v.anchor
          v.anchor = v.a
          v.moved = true
        elif ui.clicks >= 2 and v.anchor.item >= 0:
          (v.a, v.b) = wordOf(page, v.anchor)
          v.anchor = v.a
          v.moved = true
          v.word = true
          markDouble(id)
        else:
          v.a = noSel()
          v.b = noSel()
    elif canInput() and ui.pressed and blockSel == id and ui.popup == 0 and
         ui.active != id + 13:
      blockSel = 0                              # (a press somewhere else lets it go)
      v.a = noSel()
      v.b = noSel()
    if v.dragging and (ui.mouseDown or ui.released) and not finger():
      let far = abs(ui.mx - v.pressX) > 3 or abs(ui.my - v.pressY) > 3
      if far: v.moved = true
      if v.moved and v.anchor.item >= 0 and (far or not v.word):
        v.a = v.anchor
        v.b = hitText(page, clamp(ui.mx, r.x, r.x + r.w) - r.x, clamp(ui.my, r.y, r.y + r.h) - r.y)
    if finger() and hit.clicked and v.touch:
      v.a = noSel()                             # (a tap lets a finger's selection go)
      v.b = noSel()
      v.touch = false
    if blockSel == id and canInput() and CtrlPressed in ui.mods and ui.focus == 0 and
       not ui.keyUsed:
      if ui.key == KeyC and v.hasSel:
        putClipboardText(selectedText(page, v))
        ui.keyUsed = true
      elif ui.key == KeyA:
        selectAllOf(page, v)
        ui.keyUsed = true
    endKeepSides()
  if page.bg != 0: fill(r, colorOf(page.bg, th.field, forBg))
  var hoverLink = -1
  var overText = false
  pushClip(clip)
  beginKeepSides(r)        # (0.99.38: the page lays out its own sides, as `htmlView`'s -- not mirrored)
  drawPage(page, r.x, r.y, clip, (if selectable: addr v else: nil), canInput() and mouseIn(clip),
           hoverLink, overText)
  endKeepSides()
  popClip()
  if selectable:
    beginKeepSides(r)
    touchSelectDraw(page, v, clip, r.x, r.y)
    endKeepSides()
    result.picked = selectionMenu(id, page, v, clip, r.x, r.y, menu, block1 = true)
    if v.hasSel and blockSel != id:
      # (a long press's word, Select all from its menu: this block's selection now)
      if blockSel != 0: views.del blockSel
      blockSel = id
    if overText and hoverLink < 0 and canHover(): ui.cursor = curIbeam
    if ui.released or not ui.mouseDown: v.dragging = false
    tellSelection(result, id, page, v)
    if blockSel == id: views[id] = v
  if hoverLink >= 0 and hoverLink < page.links.len:
    result.hover = page.links[hoverLink]
    ui.cursor = curHand
    if hit.clicked and not v.moved: result.link = page.links[hoverLink]
  if hit.clicked and result.link.len == 0 and not v.moved and not v.word and not chose and
     not v.hasSel:
    passClick()             # (0.99.45: nothing chosen, no link: a feed row's tap -- Jamra's replies)
  result.wantedImages = page.wanted
  if accessOn:
    accessNode(arTextArea, value = plainOf(html, page), id = id, r = r,
               states = {asReadOnly, asMultiLine})
  ui.lastId = id
  ui.lastRect = r

proc htmlToText*(html: string): string =
  ## The plain text of a mail: paragraphs, "- " bullets, links as "text
  ## <url>", quotes with "> ", hidden text left out.
  docOf(html, hash(html)).plainText()

type HtmlPageInfo* = object
  ## A page as `htmlView` lays it out at a width (for tests, printing,
  ## tools): its size and what is where, in page coordinates.
  height*: int                                   ## its content's height
  right*: int                                    ## where its widest content ends
  text*: string                                  ## its text as Ctrl+A, Ctrl+C copies it
  words*: seq[tuple[text: string; r: Rect]]      ## the pieces of text drawn
  links*: seq[tuple[url: string; r: Rect]]       ## where each link can be clicked
  images*: seq[tuple[src: string; r: Rect; shown: bool]]  ## pictures (shown: it has the picture)
  wantedImages*: seq[string]                     ## as `HtmlEvent.wantedImages`

proc htmlPageInfo*(html: string; width: int; baseDir = ""; images: HtmlImageSource = nil;
                   zoom = 1.0): HtmlPageInfo =
  ## `html` laid out `width` pixels wide (its content, without the view's
  ## padding) at `zoom`, as `htmlView` and `htmlBlock` show it.
  let p = pageOf(html, max(20, width), baseDir, images, layoutZoom(zoom))
  result.height = p.height
  result.right = p.right
  result.text = allText(p)
  result.wantedImages = p.wanted
  for d in p.items:
    let r = rect(int(d.x), int(d.y), int(d.w), int(d.h))
    case d.kind
    of dkText: result.words.add (d.text, r)
    of dkImage: result.images.add (d.src, r, true)
    of dkMissing: result.images.add (d.src, r, false)
    else: discard
    if d.link >= 0 and d.kind in {dkText, dkImage, dkMissing, dkLinkArea} and d.link < p.links.len:
      result.links.add (p.links[d.link], r)

# ---- web pages ----------------------------------------------------------------------------------

type
  WebEngine* = enum
    ## Which engine shows a `webView`'s pages.
    weAuto     ## the system's in an Android app, the kit's own elsewhere
    weSystem   ## the system's where it has one (WebKitGTK, WebView2, WKWebView,
               ## Android's WebView), else the kit's own
    weKit      ## the kit's own everywhere: local pages drawn by it, pages on
               ## the web opened in the browser
  WebResult* = object
    ## The answer of a script run with `webRun`.
    id*: int             ## what `webRun` returned
    value*: string       ## its value as JSON ("" for undefined)
    error*: string       ## the error it raised ("" when none)
  WebEvent* = object
    ## What a `webView` shows and what happened in it this frame.
    url*: string         ## the page shown now (after links followed in it)
    title*: string       ## its title ("" while there is none)
    progress*: int       ## how much of it is loaded, 0..100
    loading*: bool       ## the page is still loading
    canGoBack*: bool     ## there is a page before (`webGoBack`)
    canGoForward*: bool  ## there is one after (`webGoForward`; the system's engine)
    link*: string        ## a link clicked in a page the kit shows itself
    opened*: bool        ## the page was handed to the browser
    back*: bool          ## (Android) Back pressed in the page with no page before
    native*: bool        ## the system's engine shows it
    messages*: seq[string]   ## what the page posted (`retro.post(text)` in its scripts)
    results*: seq[WebResult] ## the answers of `webRun`
    blocked*: seq[string]    ## addresses it was kept from (`webAllow`); the app may
                             ## `openUrl` them
    asked*: seq[WebPermission]   ## what the page asked to use and was not allowed
                                 ## (`webPermit`)
    downloads*: seq[WebDownload] ## files it downloads into the Downloads folder (each
                                 ## as it goes; a finished or failed one once)
    kept*: int           ## requests `webBlockList` kept the page from since the last
                         ## frame (where the engine tells: WebView2, Android)
    fullscreen*: bool    ## the page has an element in full screen (a video's own
                         ## button): the app may give the view the whole window
    ready*: bool         ## (0.99) the page finished loading this frame: once a page --
                         ## run a script on it, show it, take a placeholder away
    favicon*: string     ## (0.99.32) the page's icon: a PNG's path, else its address ("" none)
    security*: WebSecurity   ## ... how safely it came (https, http, a certificate wrong)
    windows*: seq[string]    ## ... addresses it asked to open in a new window this frame: the
                             ## app opens them (a new tab) or not -- the engine opens none
    windowKeys*: seq[string] ## (0.99.52) ... beside each: the key of the page the engine has made for it, its
                             ## `window.opener` the page that asked (a sign-in window needs it): the tab's
                             ## `webView(url, key = ...)` with that key is that page. "" where it made none: a
                             ## key of the app's own. One not shown in a minute is let go of (GeckoView)
    menu*: WebMenu       ## ... a long press or a right click in it this frame (`menu.shown`)
    findCurrent*, findTotal*: int  ## ... find in page (`webFind`): the match shown (1 the
                                   ## first), how many there are; 0 none
    alone*: tuple[w, h: int] ## (0.99.52) the size of the page's video that fills it now (`webVideoAlone`);
                             ## 0, 0: none, the page as it is
    hidden*: bool        ## (0.99.61) nothing of it is on the screen now: scrolled away, or under a dialog where the
                         ## engine's view lies over the window. Its page waits, one never shown is not made -- but
                         ## scrolled away it is made, loads and answers all the same while scripts are run in it
                         ## (`webRun`, 15 seconds after the last)
  WebEngineProcs* = object
    ## (0.99.18) An engine a `webView` is shown by, besides the kit's own: what the kit asks of it,
    ## each for the view `key` -- `registerWebEngine` names it, `webView(..., engineName =
    ## "name")` picks it. The system's own is one of them ("system": WebKitGTK, WebView2,
    ## WKWebView; Android's goes through its Java), registered by the kit; another -- a CEF of
    ## your own, a WPE WebKit -- is registered by the package that brings it. Every proc is
    ## needed but `available` (nil: always), `suspend`, `mute`, `autoplay` and `focus` (nil:
    ## nothing done). `take` gives what happened since it was last asked (`WebNativeState`).
    available*: proc (): bool {.nimcall.}
    show*: proc (key: string; r: Rect; url: string; zoom: float) {.nimcall.}
      ## shown at `r` (the window's pixels), the page `url`, its pixels `zoom` times its own
    hide*, close*, suspend*: proc (key: string) {.nimcall.}
    nav*: proc (key: string; what: WebNav) {.nimcall.}
    run*: proc (key, js: string) {.nimcall.}
    allow*: proc (key: string; hosts: seq[string]) {.nimcall.}
    take*: proc (key: string): WebNativeState {.nimcall.}
      ## (its `url` and `title` may both be "" while they stay the same: 0.99.21)
    snap*: proc (key: string) {.nimcall.}
    permit*: proc (key: string; allowed: set[WebPermission]) {.nimcall.}
    mute*: proc (key: string; on: bool): bool {.nimcall.}
    autoplay*: proc (key: string; on: bool) {.nimcall.}
    focus*: proc (key: string) {.nimcall.}
    shutdown*: proc () {.nimcall.}
    frames*: proc (): bool {.nimcall.}
      ## (0.99.19) whether it can draw pages in the app's frame now (nil: it cannot): then
      ## `frame`, `picture` and `input` are needed too
    frame*: proc (key: string; w, h: int; url: string; zoom: float) {.nimcall.}
      ## the page off the screen, `w` x `h` pixels, at `zoom`
    picture*: proc (key: string; into: var Bitmap): bool {.nimcall.}
      ## its newest picture into `into` (made at its size), `changed`: true when it is newer
    input*: proc (key: string; e: WebInput) {.nimcall.}
      ## what the user did to it, in its pixels
    # (0.99.32: a browser's -- each nil where the engine has none, `caps` saying what it has)
    restore*: proc (key: string) {.nimcall.}
      ## a page let go of (`suspend`) brought back: its history and its place in the page
    find*: proc (key, text: string; forward: bool) {.nimcall.}
      ## find in page ("" the matches cleared); its count in `take`'s `findCurrent`, `findTotal`
    setting*: proc (key, name, value: string) {.nimcall.}
      ## a page's own setting: "ua" (the engine's name for itself, "" its own), "desktop" and
      ## "dark" ("1", "0"), "profile" (its group's name) and "private" ("1") before it is shown
    rules*: proc (rules: seq[WebRule]) {.nimcall.}
      ## each request's rules (`webRules`), every page
    inject*: proc (items: seq[WebInjection]) {.nimcall.}
      ## the scripts and styles put in each site's pages (`webInject`)
    caps*: proc (): set[WebCapability] {.nimcall.}
      ## what it can do (nil: what its procs say)
    place*: proc (key: string; r: Rect; under: bool) {.nimcall.}
      ## each frame the page is drawn: its place, the window's logical pixels, under the app's
      ## drawing or over it -- for an engine whose view the kit lays out (a package's `glueView`)
    sleep*: proc (key: string) {.nimcall.}
      ## (0.99.33) the page let go of, its history and place kept (`webSuspend`) -- its memory given
      ## back; shown again, it comes back. nil: `setting(key, "sleep", "1")`, else `suspend`
    alone*: proc (key: string; on: bool) {.nimcall.}
      ## (0.99.52) the page's best video over all of it, or back (`webVideoAlone`): said in `take`'s
      ## `alone`. nil: a script does it, in the page and its frames of the same site
    cut*: proc (key: string; w, h: int; holes: openArray[Rect]): bool {.nimcall.}
      ## (0.99.48) its view, `w` x `h` pixels, with `holes` (its own pixels) left open: a menu of the
      ## app's over the page shows there, the page alive round it; none: whole again. false (or nil):
      ## it cannot -- the page is hidden while the menu is over it, its picture in its place
    told*: proc (): int {.nimcall.}
      ## (0.99.33) how many times it said a page changed, from the start -- it wakes the app then
      ## (`webNativeChanged`); its pages are taken when it changes and every 5 seconds, not looked
      ## at every second at rest. nil: it does not say (looked at as before)
  WebMode = enum wmKit, wmRelay, wmNative
  WebState = ref object
    ev: WebEvent                  # (0.99.21: its event, kept: `webView` gives it, not a copy)
    kitFor: string                # (0.99.20: the address `kitHtml` and `kitTitle` were read from)
    kitHtml, kitTitle: string     # (an "html:" page the kit shows: its HTML and title, read once)
    asked: string        ## the address the app gave last
    cur: string          ## shown now
    history: seq[string]
    drawn: int           ## the frame it was last drawn in
    newsAt: int          ## (0.99.52) ... `webEvents` last asked in
    mode: WebMode        ## who shows it
    eng: int             ## (0.99.18) ... with wmNative: which registered engine (0: the system's)
    shown: bool          ## the system's view is on screen
    under: bool          ## under the app's drawing (Android, 0.99): told to the system's side
    underSent: bool
    readyFor: string     ## (0.99) the page last said `ready`
    muted: int           ## (0.99) `webMute`: 0 not asked, 1 muted, 2 sound back
    sent: string         ## ... with this address
    rect: Rect           ## ... at this place, in screen pixels
    radius: float        ## (0.99.44) its corners, rounded this much (logical pixels; 0 square)
    radiusSent: float    ## ... as told to Android's side
    zoomSent: float      ## ... at this zoom
    polledAt: int
    toldSeen: int        ## (0.99.33) the engine's count of changes when it was last taken
    title: string
    progress: int
    canBack, canForward, backOut: bool
    zoom: float          ## `webZoom` (1: as it is)
    hosts: seq[string]   ## `webAllow`
    hostsSent: bool
    pending: seq[string] ## scripts asked before the page was shown
    messages: seq[string]
    results: seq[WebResult]
    blocked: seq[string]
    refused: seq[WebPermission]
    downloads: seq[WebDownload]
    permit: set[WebPermission]
    permitSent: bool     ## (sent to the page's engine)
    permitSet: bool      ## (`webPermit` was called)
    snapshot: Bitmap     ## the page as it was last seen (drawn while it is hidden)
    snapAt: int          ## when one was asked (ms)
    drawnAt: int         ## (0.99.33) when `webView` last drew it (ms): a page hidden that long
    shownAt: int         ## when the view was shown (ms; a picture taken just after
                         ## may come before the engine drew it)
    wasCovered: bool     ## it was under a menu or dialog the frame before
    holes: seq[Rect]     ## (0.99.48) what is left open in its view: the app's menus over it
    cutFor: Rect         ## ... for the view at this place
    noCut: bool          ## ... it cannot
    framed: bool         ## (0.99.19) drawn in the app's frame: the engine's pictures (`inFrame`)
    frame: Bitmap        ## ... its newest
    frameAt: int         ## ... when it came (ms)
    framePt: Point       ## ... where the pointer was told it is last (the page's pixels)
    frameIn: bool        ## ... over the page then
    frameFocus: bool     ## ... the page has the keyboard (told so)
    frameVer: int        ## ... (Android) the number of the copy taken last
    frameOff: Point      ## ... where it starts in the page (a part off the window: not copied)
    frameSent: bool      ## ... (Android) the page's copies asked for
    hbOn: bool           ## ... (0.99.21, Android, Vulkan) as HardwareBuffers read in place
    hbFrom: int          ## ... since when (none came in 3 s: the window's copies instead)
    hbTex: Tex           ## ... the texture the newest is drawn into, its size, its number
    hbW, hbH, hbVer, hbEpoch: int
    goneTimes: int       ## (0.99.19) its engine went: how many times in a row, a minute apart
    goneAt: int          ## ... the last
    frameAsk: JavaAsked
    kept: int            ## (requests the block list refused, for the event)
    fullscreen: bool     ## the page has an element in full screen
    favicon: string      ## (0.99.32) its icon, how safely it came, the windows it asked for,
    security: WebSecurity  ## its menu, find in page's matches
    windows, windowKeys: seq[string]
    alone: tuple[w, h: int]
    menu: WebMenu
    findCurrent, findTotal: int
    suspended: bool      ## ... let go of by `webSuspend`: brought back when shown
    settings: Table[string, string]   ## ... `webSetting`'s, sent again each time it is made
    runAt: int                        ## (0.99.61) when a script was last run in it (0: never)
    file: tuple[path, text: string; stamp: Time]
    token: string        ## (the kit's calls carry it: not a frame's of the page)
    trusted: seq[string] ## other sites whose pages may call the app (`webTrust`)
    pageGen: int         ## (counts the pages shown: a call is closed with its page)
    ownBars: bool        ## `webScrollBars`: the page's scroll bars are the kit's
    sb: array[6, int]    ## (the page's scroll: x, y, its width, height, the view's
                         ##  width, height -- in the page's pixels)
    sbAt: int            ## (when they last changed: followed closely then)
    changedAt: int       ## (when the page last did something: looked at often then)

var webEnginesIn: seq[tuple[name: string; e: WebEngineProcs]]

proc webEngines(): var seq[tuple[name: string; e: WebEngineProcs]] =
  ## (the engines registered, the system's first -- put in as they are first asked for, 0.99.47: a
  ## program that shows no web page is linked without what drives one, 84 KB)
  if webEnginesIn.len == 0:
    webEnginesIn.add ("system", WebEngineProcs(
      available: webNativeAvailable, show: webNativeShow, hide: webNativeHide, close: webNativeClose,
      suspend: webNativeSuspend, nav: webNativeNav, run: webNativeRun, allow: webNativeAllow,
      take: webNativeTake, snap: webNativeSnap, permit: webNativePermit, mute: webNativeMute,
      autoplay: webNativeAutoplay, focus: webNativeFocus, shutdown: webNativeShutdown,
      frames: webNativeFrames, frame: webNativeFrame, picture: webNativePicture, input: webNativeInput,
      told: (if webNativeTells: webNativeTold else: nil),
      sleep: (when declared(webNativeSleep): webNativeSleep else: nil), cut: webNativeCut,
      setting: (when declared(webNativeSetting): webNativeSetting else: nil)))
  webEnginesIn

proc registerWebEngine*(name: string; e: WebEngineProcs) =
  ## (0.99.18) `e` shows the `webView`s that ask for it by `name` (`engineName`): an engine of a
  ## package's -- CEF, WPE WebKit -- beside the system's ("system", the kit's). The same name again
  ## replaces it.
  for x in webEngines().mitems:
    if x.name == name:
      x.e = e
      return
  webEngines().add (name, e)

proc webEngineNames*(): seq[string] =
  ## (0.99.18) The engines registered, in order ("system" first), those that can show a page here.
  for x in webEngines():
    if x.e.available == nil or x.e.available(): result.add x.name

template engOf(w: WebState): WebEngineProcs = webEngines()[w.eng].e


proc webEngineMissing(): string =
  ## (0.99.43: why a page is the kit's own -- said with a `webRun` it cannot answer)
  when defined(linux) and not androidApp:
    if getEnv("DISPLAY").len == 0:
      "WebKitGTK needs an X server: no DISPLAY, and no Xvfb to start one"
    else: "the system's engine not asked for (engine = weSystem), or WebKitGTK 4.1 not installed"
  else: "the system's engine not asked for (engine = weSystem), or not there"

proc warmWebEngine*() =
  ## (0.99.35) The system's web engine started now -- its thread, its process --, nothing waited
  ## for: call it as the app starts (before its first frame, or in it) when it will show a page
  ## soon, and the first page does not wait for the engine to start (Retro Navigator's cold first
  ## frame: 3.9 s once). WebKitGTK and WebView2; nothing elsewhere (each starts with its first
  ## page). The kit's own engine needs none.
  webNativeWarm()

proc engineFromEnv(): WebEngine =
  case getEnv("RETRO_WEB").toLowerAscii
  of "system", "native": weSystem
  of "kit": weKit
  else: weAuto

var
  useSystemWebView* = androidApp
    ## Pages are the system's WebView through `systemCall` ("web.show"...), as
    ## on Android (tests turn it on with a fake `systemRelays.call`).
  webEngine* = engineFromEnv()
    ## The engine of every `webView` not given one ($RETRO_WEB: "system",
    ## "kit", "auto").
  webs: Table[string, WebState]
  hooked = false
  webRunIds = 0

proc webAvailable*(): bool =
  ## (0.99.38) A web page can be shown here by `webView` -- the system's WebView on Android, a
  ## registered engine elsewhere -- (Jamra's: `webEngineNames` has no "system" on Android, whose
  ## page is the system's by another way, and the app said there was none).
  useSystemWebView or webEngineNames().len > 0

type
  WebCall* = ref object
    ## A call of a page to a function of the app (`webBind`, `webHandle`):
    ## answer it once (`reply`, `fail`), or `send` it values one by one --
    ## the page's `retro.stream` -- and `finish`. Now or in a later frame.
    key*: string          ## the `webView` whose page called
    name*: string         ## the function it called
    args*: JsonNode       ## its arguments (a JSON array)
    id: int
    gen: int
    done: bool
  WebHandler* = proc (c: WebCall) {.closure.}
    ## What the app does when its pages call a function (`webHandle`).

var
  webHandlers: Table[string, WebHandler]
  appStarts: Table[string, string]     # (`webStartScript`'s, by key)
  barKeys: seq[string]                 # (`webScrollBars`: the views with the kit's)
  tokenRng = initRand(int64(epochTime() * 1_000_000) xor int64(getCurrentProcessId()) * 7919)

proc webInfoState*(info: string): WebNativeState =
  ## (0.99.32) A page's state as Android's WebView glue tells it ("web.info": its address, title,
  ## progress, can go back, Back with no page before, can go forward, then its notes, each a letter
  ## and what it says) -- an engine of a package that answers the same way (`retro_geckoview`)
  ## gives its `take` with this.
  if info.len == 0 or info == "\0": return
  let p = info.split('\t', 6)
  if p.len >= 5:
    result.url = p[0]
    result.title = p[1]
    result.progress = (try: clamp(parseInt(p[2]), 0, 100) except ValueError: 100)
    result.canBack = p[3] == "1"
    result.backOut = p[4] == "1"
  if p.len >= 6: result.canForward = p[5] == "1"
  if p.len >= 7:
    for n in p[6].split('\2'):
      if n.len == 0: continue
      case n[0]
      of 'b': result.blocked.add n[1 .. ^1]
      of 'k': result.kept += (try: parseInt(n[1 .. ^1]) except ValueError: 0)
      of 'f': result.fullscreen = n == "f1"
      of 'g': result.gone = true
      of 'p':
        for p in WebPermission:
          if ($p)[2 .. ^1].toLowerAscii == n[1 .. ^1]: result.asked.add p
      of 'd':
        # (a download: url, file, progress, done/failed -- 0.99.32: its name, type, size)
        let d = n[1 .. ^1].split('\3')
        if d.len >= 4:
          result.downloads.add WebDownload(url: d[0], file: d[1],
            progress: (try: parseInt(d[2]) except ValueError: 0), done: d[3] == "1",
            failed: d[3] == "-1", name: (if d.len > 4: d[4] else: ""),
            mime: (if d.len > 5: d[5] else: ""),
            size: (if d.len > 6: (try: parseBiggestInt(d[6]) except ValueError: -1'i64) else: -1'i64))
      # (0.99.32: its icon, how safely it came, a window asked for, a menu, find's matches)
      of 'I': result.favicon = n[1 .. ^1]
      of 'K':
        # (0.99.33: one of the app's shortcuts pressed in the page -- its index)
        let k = (try: parseInt(n[1 .. ^1]) except ValueError: -1)
        if k >= 0: result.appKeys.add k
      of 'U':
        # (0.99.33: a file input pressed -- several or one, the kinds it takes)
        let u = n[1 .. ^1].split('\x03')
        result.fileAsked = true
        result.fileMultiple = u[0] == "1"
        result.fileAccept = if u.len > 1: u[1] else: ""
      of 'S': result.security = WebSecurity(clamp((try: parseInt(n[1 .. ^1]) except ValueError: 0), 0, 3))
      of 'N':
        # (0.99.52: and the key of the page made for it)
        let w = n[1 .. ^1].split('\3')
        result.windows.add w[0]
        result.windowKeys.add (if w.len > 1: w[1] else: "")
      of 'A':
        # (0.99.52: a video alone in the page, its size -- 0, 0: none)
        let a = n[1 .. ^1].split('\3')
        if a.len >= 2:
          result.alone = ((try: parseInt(a[0]) except ValueError: 0), (try: parseInt(a[1]) except ValueError: 0))
          result.aloneTold = true
      of 'C':
        let c = n[1 .. ^1].split('\3')
        if c.len >= 5:
          result.menu = WebMenu(shown: true, x: (try: parseInt(c[0]) except ValueError: 0),
                                y: (try: parseInt(c[1]) except ValueError: 0), link: c[2],
                                image: c[3], text: c[4])
      of 'F':
        let f = n[1 .. ^1].split('\3')
        if f.len >= 2:
          result.findCurrent = (try: parseInt(f[0]) except ValueError: 0)
          result.findTotal = (try: parseInt(f[1]) except ValueError: 0)
      of 'P':
        # (a picture of the page an engine made since: a PNG, taken and let go of)
        let pic = try: decodePng(readFile(n[1 .. ^1])) except CatchableError: nil
        if pic != nil: result.snapshot = pic
        try: removeFile(n[1 .. ^1]) except OSError: discard
      else: result.notes.add n[1 .. ^1]

proc relayTake(key: string): WebNativeState =
  ## (the Android protocol: "web.info")
  webInfoState(systemCall("web.info", key))

proc localPath(u: string): string

proc engShow(w: WebState; key: string; r: Rect; asked: string) =
  let zoom = if w.zoom > 0: w.zoom else: 1.0
  # (a path, "file://" address, "./" or "~" path as the whole path the
  #  engines take)
  let path = if asked.toLowerAscii.startsWith("html:"): "" else: localPath(asked)
  let url = if path.len > 0: path.absolutePath.normalizedPath else: asked
  case w.mode
  of wmRelay:
    discard systemCall("web.show", key & "\t" & $r.x & "\t" & $r.y & "\t" & $r.w &
                       "\t" & $r.h & "\t" & url)
    if zoom != w.zoomSent and (w.zoomSent != 0 or zoom != 1.0):
      discard systemCall("web.zoom", key & "\t" & $int(zoom * 100))
  of wmNative:
    # (the page's pixels as the kit's: its size times the zoom asked)
    w.engOf.show(key, r, url, zoom * ui.k * float(pxScale))
  of wmKit: discard
  w.zoomSent = zoom

proc engHide(w: WebState; key: string) =
  case w.mode
  of wmRelay: discard systemCall("web.hide", key)
  of wmNative: w.engOf.hide(key)
  of wmKit: discard

proc engNav(w: WebState; key: string; what: WebNav): bool =
  case w.mode
  of wmRelay:
    let r = systemCall("web." & ($what)[2 .. ^1].toLowerAscii, key)
    r == "1" or (what notin {wnBack, wnForward} and r != "\0")
  of wmNative:
    w.engOf.nav(key, what)
    true
  of wmKit: false

proc engRun(w: WebState; key, js: string) =
  w.changedAt = ui.now                  # (its answer, its effect: looked for soon)
  case w.mode
  of wmRelay: discard systemCall("web.run", key & "\t" & js)
  of wmNative: w.engOf.run(key, js)
  of wmKit: discard

proc engAllow(w: WebState; key: string) =
  case w.mode
  of wmRelay: discard systemCall("web.allow", key & "\t" & w.hosts.join("\t"))
  of wmNative: w.engOf.allow(key, w.hosts)
  of wmKit: discard
  w.hostsSent = true

proc meets(a, b: Rect): bool =
  let i = intersect(a, b)
  i.w > 0 and i.h > 0

proc engSnap(w: WebState; key: string) =
  ## A picture of the page now (some engines give it later).
  case w.mode
  of wmRelay:
    let tmp = privateTempDir("retro-web") / ($getCurrentProcessId() & ".png")
    if systemCall("web.snap", key & "\t" & tmp) == "1":
      let pic = try: decodePng(readFile(tmp)) except CatchableError: nil
      if pic != nil: w.snapshot = pic
      try: removeFile(tmp) except OSError: discard
  of wmNative: w.engOf.snap(key)
  of wmKit: discard
  w.snapAt = ui.now

proc engPermit(w: WebState; key: string) =
  case w.mode
  of wmRelay:
    var l: seq[string]
    for p in w.permit: l.add ($p)[2 .. ^1].toLowerAscii
    discard systemCall("web.permit", key & "\t" & l.join(","))
  of wmNative: w.engOf.permit(key, w.permit)
  of wmKit: discard
  w.permitSent = true

proc engTold(w: WebState): int =
  ## (0.99.33: how many times the engine said a page changed; -1: it does not say)
  case w.mode
  of wmRelay: (if systemRelays.webChanged != nil: systemRelays.webChanged() else: -1)
  of wmNative: (if w.engOf.told != nil: w.engOf.told() else: -1)
  else: -1

proc downloading(w: WebState): bool =
  ## (a download not ended: its progress looked at, the engine does not tell it)
  for d in w.downloads:
    if not d.done and not d.failed: return true

proc engTake(w: WebState; key: string): WebNativeState =
  case w.mode
  of wmRelay: relayTake(key)
  of wmNative: w.engOf.take(key)
  of wmKit: WebNativeState(progress: 100)

proc framesPoll(): bool {.nimcall.} =
  ## (0.99.19, while the app waits for input: a framed page's new picture taken -- a frame for it)
  for k in webs.keys:             # (not `pairs`: its keys copied each time)
    let w = webs[k]
    if w.framed and w.shown and w.mode == wmNative and w.engOf.picture != nil and
       w.engOf.picture(k, w.frame):
      w.frameAt = ui.now
      result = true

var webSleepAfter* = 10 * 60_000
  ## (0.99.34) A page of the system's engine not shown this long, ms -- a tab behind -- is put to
  ## sleep by itself (`webSuspend`): its history and place kept, its view and the memory of its web
  ## process let go; shown again, it is where it was. 0: never, but when memory runs short.

proc webSuspend*(key: string)

var webRestAt = 0                 # (0.99.51: when the engine gives its memory back, ms; 0: not asked)

proc webPagesHeld*(): int =
  ## (0.99.51) How many pages hold a view of the system's engine now -- shown or behind --, those put to sleep
  ## (`webSuspend`) not counted. None: the engine gives its memory back a few seconds later.
  for w in webs.values:
    if w.mode != wmKit and not w.suspended and w.drawnAt > 0: inc result

proc webRestSoon() =
  ## (0.99.51, Ramsa TV's 2: after the last web view 90 MB of its engine's stayed with the program for as long as
  ## it ran. No page held: a few seconds later -- the user may open another -- it is asked to let go)
  if webPagesHeld() == 0:
    webRestAt = max(1, ui.now + 5000)
    wakeIn(5050)

proc webFrameHook() {.nimcall.} =
  ## Views not drawn in the frame before go away (the system's view is
  ## not part of the kit's drawing: it would stay over the window).
  var framedNow = false
  for w in webs.values:          # (not `pairs`: its keys copied, every frame -- 0.99.20)
    if w.framed and w.shown and w.drawn >= ui.frameNo - 1: framedNow = true
  if not framedNow:
    # (0.99.19: no page in the frame now -- the wait for input asks for none of their pictures)
    let i = idlePollers.find(framesPoll)
    if i >= 0: idlePollers.delete(i)
  for k in webs.keys:
    let w = webs[k]
    if w.shown and w.drawn < ui.frameNo - 1:
      w.engHide(k)
      w.shown = false
      # (one not shown for good -- a tab behind -- uses less: WebView2 stops
      #  it, Android pauses it; it goes on when it is shown again)
      if w.mode == wmNative and w.engOf.suspend != nil: w.engOf.suspend(k)   # (Android's "web.hide" pauses it)
      if webSleepAfter > 0: wakeIn(webSleepAfter + 50)    # (a frame then, to put it to sleep)
  if webSleepAfter > 0:
    var sleepy: seq[string]
    for k, w in webs:
      if w.mode != wmKit and not w.shown and not w.suspended and w.drawnAt > 0 and
         ui.now - w.drawnAt > webSleepAfter:
        sleepy.add k
    for k in sleepy: webSuspend(k)
  if webRestAt > 0 and ui.now >= webRestAt:
    webRestAt = 0
    if webPagesHeld() == 0:
      profiled("system: the web engine told to give its memory back"):
        if useSystemWebView: discard systemCall("web.rest", "")
      trimHeapSoon()

proc webLetGo*() =
  ## (0.99.51) Every page not on the screen put to sleep now (`webSuspend`: its history and place kept, shown
  ## again as it was) and, when none is left, the engine's memory given back at once -- before something
  ## large of the app's own. By itself: a page hidden for `webSleepAfter`, the engine a few seconds after the
  ## last page was closed or put to sleep.
  var sleepy: seq[string]
  for k, w in webs:
    if w.mode != wmKit and not w.suspended and w.drawnAt > 0 and w.drawn < ui.frameNo - 1: sleepy.add k
  for k in sleepy: webSuspend(k)
  if webPagesHeld() == 0:
    webRestAt = max(1, ui.now)
    ui.redraw = true

proc webStopAll() {.nimcall.} =
  ## The app ends: every system view let go, the engine stopped.
  for k, w in webs:
    if w.mode == wmRelay: discard systemCall("web.close", k)
  webs.clear()
  for x in webEnginesIn:
    if x.e.shutdown != nil: x.e.shutdown()

proc callShim(token: string): string =
  ## (in the top page only: `retro.call`, `retro.stream`, `retro.on` -- what
  ## they post carries `token`, which a frame of another site cannot read)
  "(function(){var B=window.retro;if(window.top!==window||!B||B.call)return;" &
    "var post=B.post.bind(B),n=0,w={},ev={},R={post:function(m){post(String(m))}};" &
    "var ask=function(name,a,item){return new Promise(function(ok,no){var id=++n;" &
    "w[id]={ok:ok,no:no,item:item,m:String(name)};" &
    "post('\\u0006" & token & "'+JSON.stringify({c:String(name),i:id,a:a,s:item?1:0}))})};" &
    "R.call=function(name){return ask(name,[].slice.call(arguments,1))};" &
    "R.stream=function(name,args,item){return ask(name,args||[],item||function(){})};" &
    "R.on=function(name,f){(ev[name]=ev[name]||[]).push(f);" &
    "return function(){ev[name]=(ev[name]||[]).filter(function(g){return g!==f})}};" &
    "R.__r=function(id,k,v){var x=w[id];if(!x)return;if(k===2){try{x.item(v)}catch(e){}return}" &
    "delete w[id];if(k===0)x.ok(v);else{var e=new Error(String(v));e.name='CallError';" &
    "e.method=x.m;x.no(e)}};" &
    "R.__e=function(name,v){(ev[name]||[]).slice().forEach(function(f){try{f(v)}catch(e){}})};" &
    "window.retro=R})();"

const BarsScript = "(function(){var R=window.retro;if(window.top!==window||!R||window.__retroBars)return;" &
  "window.__retroBars=1;var post=R.post,d=document,last='',q=0;" &
  # (the page's own scroll bars hidden: a sheet not in the page, else a <style>)
  "var css='html:root{scrollbar-width:none!important}html:root::-webkit-scrollbar{display:none!important;" &
  "width:0!important;height:0!important}',sheet=null,el=null;" &
  "var put=function(){try{if(!sheet){sheet=new CSSStyleSheet();sheet.replaceSync(css)}" &
  "if(d.adoptedStyleSheets.indexOf(sheet)<0)d.adoptedStyleSheets=d.adoptedStyleSheets.concat([sheet]);" &
  "return}catch(e){}if(!el){el=d.createElement('style');el.id='__retro_bars';el.textContent=css}" &
  "var p=d.head||d.documentElement;if(p&&el.parentNode!==p)p.appendChild(el)};put();" &
  # (where the page is scrolled, how big it is, how much shows: to the app)
  # (a page that does not scroll -- overflow hidden -- as big as the view)
  "var no=function(a,b){return /hidden|clip/.test(a)||/hidden|clip/.test(b)};" &
  "var send=function(){q=0;var e=d.scrollingElement||d.documentElement;if(!e)return;" &
  "var h=getComputedStyle(d.documentElement),b=d.body?getComputedStyle(d.body):h;" &
  "var sw=no(h.overflowX,b.overflowX)?innerWidth:e.scrollWidth;" &
  "var sh=no(h.overflowY,b.overflowY)?innerHeight:e.scrollHeight;" &
  "var m=[Math.round(scrollX),Math.round(scrollY),sw,sh,innerWidth,innerHeight].join(',');" &
  "if(m!==last){last=m;post('\\u0007'+m)}};" &
  "var later=function(){if(!q)q=requestAnimationFrame(send)};" &
  "addEventListener('scroll',later,{passive:true});addEventListener('resize',later);" &
  "addEventListener('load',function(){put();later()});" &
  "d.addEventListener('DOMContentLoaded',function(){put();later();try{var o=new ResizeObserver(later);" &
  "o.observe(d.documentElement);if(d.body)o.observe(d.body)}catch(e){}});later()})();"

proc sendStart(key: string; w: WebState) =
  ## (the view's start script: the kit's calls, its scroll bars, then the app's)
  let js = callShim(w.token) & (if w.ownBars: BarsScript else: "") & appStarts.getOrDefault(key)
  webNativeStartScript(key, js)
  if useSystemWebView: discard systemCall("web.script", key & "\t" & js)

proc websLetGo(level: MemoryPressure) =
  ## (0.99.33: the device short of memory -- the pictures of pages not drawn this second let go;
  ## those hidden 20 seconds (0.99.34: a minute before), or every one hidden when it is critical,
  ## put to sleep: their history and place kept, shown again as they were)
  if level == mpNone: return
  var sleepy: seq[string]
  for key, w in webs:
    if ui.now - w.drawnAt > 1000:
      w.snapshot = nil
      if w.mode != wmKit and not w.suspended and (level == mpCritical or ui.now - w.drawnAt > 20_000):
        sleepy.add key
  for key in sleepy: webSuspend(key)

proc webOf(key: string): WebState =
  result = webs.getOrDefault(key, nil)
  if result == nil:
    result = WebState(progress: 100, zoom: 1.0, ownBars: key in barKeys)
    for _ in 0 ..< 4: result.token.add toHex(tokenRng.next() and 0xFFFF_FFFF'u64, 8).toLowerAscii
    webs[key] = result
    sendStart(key, result)
  if not hooked:
    hooked = true
    beginFrameHooks.add webFrameHook
    nameFrameHook(webFrameHook, "web pages' news")   # (0.99.36: the frame report names it)
    stopAppHooks.add webStopAll
    onMemoryPressure(websLetGo)

proc isWeb(u: string): bool =
  let l = u.toLowerAscii
  l.startsWith("http://") or l.startsWith("https://")

proc localPath(u: string): string =
  ## The file a "file://" address or a path names ("" when it is neither).
  if u.toLowerAscii.startsWith("file://"):
    var p = u[7 .. ^1]
    if p.len >= 3 and p[0] == '/' and p[2] == ':': p = p[1 .. ^1]   # file:///C:/...
    var r = ""
    var i = 0
    while i < p.len:
      if p[i] == '%' and i + 2 < p.len and p[i + 1] in HexDigits and p[i + 2] in HexDigits:
        r.add char(parseHexInt(p[i + 1 .. i + 2]))
        i += 3
      else:
        r.add p[i]
        inc i
    return r
  if u.len > 0 and (u[0] == '/' or u.startsWith("./") or u.startsWith("~") or
     (u.len >= 3 and u[1] == ':' and u[2] in {'/', '\\'})):
    return u.expandTilde
  ""

proc pageText(w: WebState; path: string): string =
  ## A local page's text, read again when the file changed (4 MB at most).
  let stamp = try: getLastModificationTime(path) except OSError: Time()
  if w.file.path == path and w.file.stamp == stamp: return w.file.text
  var t = ""
  try:
    var f = open(path)
    defer: f.close()
    t = newString(min(MaxHtml, int(max(0'i64, getFileSize(f)))))
    if t.len > 0: t.setLen(f.readBuffer(addr t[0], t.len))
  except IOError, OSError:
    t = ""
  w.file = (path, t, stamp)
  t

proc webCanGoBack*(key = ""): bool =
  ## (0.99.49) Whether the `webView` with `key` has a page before the one it shows (`webGoBack`): what a
  ## Back button beside it is enabled by, and `backFirst` in a card it is in.
  let w = webs.getOrDefault(key, nil)
  if w == nil: false
  elif w.mode == wmNative: w.shown and w.canBack
  elif w.mode != wmKit: w.shown
  else: w.history.len > 0

proc webGoBack*(key = ""): bool {.discardable.} =
  ## The page before in the `webView` with `key`; false when there is none.
  let w = webs.getOrDefault(key, nil)
  if w == nil: return false
  if w.mode != wmKit:
    if not w.shown or not w.canBack and w.mode == wmNative: return false
    return w.engNav(key, wnBack)
  if w.history.len == 0: return false
  w.cur = w.history.pop()
  ui.redraw = true
  true

proc webGoForward*(key = ""): bool {.discardable.} =
  ## The page after (one Back left) in the `webView` with `key`, when the
  ## system's engine shows it; false when there is none.
  let w = webs.getOrDefault(key, nil)
  if w == nil or w.mode == wmKit or not w.shown or not w.canForward: return false
  w.engNav(key, wnForward)

proc webReload*(key = "") =
  ## Loads the page of the `webView` with `key` again.
  let w = webs.getOrDefault(key, nil)
  if w == nil: return
  if w.mode != wmKit: discard w.engNav(key, wnReload)
  else:
    w.file.path = ""
    ui.redraw = true

proc webStop*(key = "") =
  ## Stops loading the page of the `webView` with `key` (the system's engine).
  let w = webs.getOrDefault(key, nil)
  if w != nil and w.mode != wmKit: discard w.engNav(key, wnStop)

proc webClose*(key = "") =
  ## Lets the `webView` with `key` go (the system's view is freed; drawing
  ## it again starts afresh).
  let w = webs.getOrDefault(key, nil)
  if w == nil: return
  case w.mode
  of wmRelay: discard systemCall("web.close", key)
  of wmNative: w.engOf.close(key)
  of wmKit: discard
  webs.del key
  if w.mode != wmKit: webRestSoon()

proc jsString(s: string): string =
  ## `s` as a JavaScript string literal.
  result = "\""
  for c in s:
    case c
    of '"': result.add "\\\""
    of '\\': result.add "\\\\"
    of '\n': result.add "\\n"
    of '\r': result.add "\\r"
    of '\t': result.add "\\t"
    of '<': result.add "\\x3c"            # (no </script> in it)
    of '\0' .. '\x08', '\x0b', '\x0c', '\x0e' .. '\x1f':
      result.add "\\x" & toHex(ord(c), 2).toLowerAscii
    else: result.add c
  result.add "\""

proc queue(w: WebState; js: string) =
  ## A script for when the page is shown (the last 64: a page never shown
  ## does not keep them all).
  if w.pending.len >= 64: w.pending.delete(0)
  w.pending.add js

proc webRun*(key: string; js: string): int {.discardable.} =
  ## Runs `js` in the page of the `webView` with `key` when the system's
  ## engine shows it, and returns a number: its answer comes in a later
  ## frame's `WebEvent.results` with that `id` -- its value as JSON, or the
  ## error it raised. With the kit's own engine nothing runs (no answer).
  ##
  ## .. code-block:: nim
  ##   let ask = webRun("docs", "document.querySelectorAll('h2').length")
  ##   for r in ev.results:
  ##     if r.id == ask: echo "headings: ", r.value
  inc webRunIds
  result = webRunIds
  let w = webOf(key)
  w.runAt = max(1, ui.now)
  # (its answer posted back as a note: "\1id\1" and JSON)
  let wrapped = "(function(){var r;try{var v=(0,eval)(" & jsString(js) & ");" &
    "r=JSON.stringify({ok:v===undefined?null:v});}catch(e){r=JSON.stringify({error:String(e)});}" &
    "if(window.retro&&window.retro.post)window.retro.post('\\u0001" & $result & "\\u0001'+r);})();"
  if w.shown: w.engRun(key, wrapped) else: w.queue wrapped

proc webPost*(key: string; message: string) =
  ## Sends `message` to the page of the `webView` with `key` (the system's
  ## engine): its scripts get it as a `retro` event on `window`
  ## (`window.addEventListener("retro", e => use(e.detail))`).
  let w = webOf(key)
  let js = "window.dispatchEvent(new CustomEvent('retro',{detail:" & jsString(message) & "}));"
  if w.shown: w.engRun(key, js) else: w.queue js

proc webAllow*(key: string; hosts: openArray[string]) =
  ## The hosts the page of the `webView` with `key` may open, and those under
  ## them ("nim-lang.org" lets "forum.nim-lang.org" in); none: any. Others are
  ## kept from it and come in `WebEvent.blocked` (the app may `openUrl` them).
  ## Local pages always may. The system's engine; the kit's own opens only
  ## local pages anyway. Called every frame, it is sent again only when the
  ## hosts change.
  let w = webOf(key)
  # (the same hosts every frame are sent once)
  var same = w.hosts.len == hosts.len
  if same:
    for i in 0 ..< hosts.len:
      if w.hosts[i] != hosts[i]:
        same = false
        break
  if not same:
    w.hosts = @hosts
    w.hostsSent = false

proc webPermit*(key: string; allowed: set[WebPermission]) =
  ## What the page of the `webView` with `key` may use when it asks: the
  ## camera, the microphone, the location, notifications (none by
  ## default). What it asks for and is not allowed comes in
  ## `WebEvent.asked`; the app may allow it then and reload the page. The
  ## system's engine (the app needs the system's permission too: an
  ## Android app `--permission:CAMERA`...).
  let w = webOf(key)
  if w.permit != allowed or not w.permitSet:
    w.permit = allowed
    w.permitSent = false
    w.permitSet = true

proc webPrint*(key: string) =
  ## Prints the page of the `webView` with `key`: the system's print
  ## dialog (the system's engine; the kit's own prints nothing here --
  ## `retroui/report` prints documents).
  let w = webs.getOrDefault(key, nil)
  if w != nil and w.mode != wmKit and w.shown: discard w.engNav(key, wnPrint)

proc webAppFolder*(folder: string) =
  ## The folder of the app's own web pages (its scripts, styles, pictures),
  ## served to pages at `webAppUrl`: an address of their own, so they may
  ## fetch each other as a site's files do (a `file://` page may not).
  webNativeAppFolder(folder.absolutePath)
  when androidApp: discard systemCall("web.appFolder", folder.absolutePath)

proc webAppUrl*(path = "index.html"): string =
  ## The address of the file `path` of the app's folder (`webAppFolder`):
  ## "app://local/PATH" (on Windows "https://app.local/PATH").
  ##
  ## .. code-block:: nim
  ##   webAppFolder(getAppDir() / "web")
  ##   webView(webAppUrl("index.html"), key = "ui", engine = weSystem)
  webNativeAppUrl(path)

proc muteScript(on: bool): string =
  ## (the page's sounds muted or back: its video and audio now, and those it adds; 0.99.1 its
  ## frames' too -- those of the same site straight, the others by a message to each, which the
  ## engine's start script there takes: WebView2's and WebKit's, every frame)
  frameMuteListener &
  "(function(m){window.__retroMute=m;function f(e){try{e.muted=m}catch(x){}}" &
  "document.querySelectorAll('video,audio').forEach(f);" &
  "(function d(w){for(var i=0;i<w.frames.length;i++){var c=w.frames[i];" &
  "try{c.__retroMute=m;c.document.querySelectorAll('video,audio').forEach(f);d(c)}catch(x){}" &
  "try{c.postMessage({__retroMute:m},'*')}catch(x){}}})(window);" &
  "if(!window.__retroMuteSeen){window.__retroMuteSeen=1;document.addEventListener('play'," &
  "function(e){if(window.__retroMute&&e.target)try{e.target.muted=true}catch(x){}},true);" &
  "new MutationObserver(function(){if(window.__retroMute)document.querySelectorAll('video,audio')" &
  ".forEach(function(e){e.muted=true})}).observe(document.documentElement,{childList:true,subtree:true})}" &
  "})(" & (if on: "true" else: "false") & ")"

proc webMute*(key: string; on: bool) =
  ## The sound of the page of the `webView` with `key` off (0.99) -- its videos and audio, those
  ## it adds later, each page it goes to -- or back on; the system's engine.
  ##
  ## 0.99.1: its frames too -- all of them where the engine mutes a page itself (WebView2,
  ## WebKitGTK), else those of its own site and those of other sites that take the message the
  ## kit's start script sends (WebKit on macOS and iOS); on Android those of its own site.
  let w = webOf(key)
  w.muted = if on: 1 else: 2
  if not useSystemWebView and w.mode == wmNative and w.engOf.mute != nil: discard w.engOf.mute(key, on)
  discard webRun(key, muteScript(on))

proc webAutoplay*(key: string; on: bool) =
  ## The pages of the `webView` with `key` play their video and sound without a tap first (0.99):
  ## from the next page loaded. Android's engine (the app's own "html:" pages always do); 0.99.1
  ## WebKitGTK the same; WebKit on macOS and iOS for a view made after it (asked before the view
  ## is first shown, or after a `webClose`); WebView2 for every page, asked before the first view
  ## is made; a browser page's iframe by its `allow` (the browser's own rule may still ask).
  if useSystemWebView: discard systemCall("web.autoplay", key & "\t" & (if on: "1" else: "0"))
  else:
    let w = webs.getOrDefault(key, nil)
    let e = if w != nil and w.mode == wmNative: w.engOf else: webEngines()[0].e
    if e.autoplay != nil: e.autoplay(key, on)

proc webFocus*(key: string) =
  ## The keyboard to the page of the `webView` with `key` (0.99.1) -- its box takes the typing, a
  ## TV remote's arrows and middle button move in it -- as a press in it gives it. Back (Esc)
  ## gives the keyboard back to the app (Android); elsewhere a press on the app does.
  if useSystemWebView:
    let w = webOf(key)
    if w.under: underFocus("web:" & key)
    else:
      if systemCall("web.focus", key) == "1": underFocus("web:" & key)
  else:
    let w = webs.getOrDefault(key, nil)
    let e = if w != nil and w.mode == wmNative: w.engOf else: webEngines()[0].e
    if e.focus != nil: e.focus(key)

proc webStartScript*(key: string; js: string) =
  ## A script run in every page of the `webView` with `key` before the
  ## page's own, when the system's engine shows it: an ad blocker, a style
  ## of the app's. Set it before the view is first shown: a view keeps the
  ## script it was made with (`webClose` makes it again at its next
  ## drawing, the page loaded afresh). WebView2 runs it in every frame of
  ## the page, WebKit in the top one; Android's WebView as the page starts
  ## loading, which may be after its first scripts.
  if js.len == 0: appStarts.del key else: appStarts[key] = js
  let w = webs.getOrDefault(key, nil)
  if w != nil: sendStart(key, w)
  else:
    webNativeStartScript(key, js)
    if useSystemWebView: discard systemCall("web.script", key & "\t" & js)

proc webScrollBars*(key: string; kit = true) =
  ## The scroll bars of the pages of the `webView` with `key` drawn by the
  ## kit beside the system's view, as the window's other scroll bars are
  ## (3.1's), not the engine's. They appear where the page is bigger than
  ## the view, follow it as it scrolls, and scroll it: the arrows, the
  ## track, the thumb, the wheel over them. The page's inner boxes keep
  ## their own. Set it before the view is first shown (`webClose` makes it
  ## again).
  if kit == (key in barKeys): return
  if kit: barKeys.add key else: barKeys.delete barKeys.find(key)
  let w = webs.getOrDefault(key, nil)
  if w != nil:
    w.ownBars = kit
    w.sb = default(array[6, int])
    sendStart(key, w)

# ---- calls from the page ----------------------------------------------------------------------

proc originOf(url: string): string =
  ## "https://example.com:8080" of an address ("" for none).
  let i = url.find("://")
  if i < 0: return ""
  var e = url.find({'/', '?', '#'}, i + 3)
  if e < 0: e = url.len
  url[0 ..< e].toLowerAscii

proc trustedPage(w: WebState): bool =
  ## The page shown may call the app: one of the app's own -- its HTML, a
  ## file, its folder's (`webAppUrl`) -- or of a site `webTrust` names.
  let u = (if w.cur.len > 0: w.cur else: w.asked).toLowerAscii
  for own in ["html:", "about:", "data:", "file:", "app:"]:
    if u.startsWith(own): return true
  let app = originOf(webNativeAppUrl("x"))
  if app.len > 0 and originOf(u) == app: return true
  originOf(u) in w.trusted

proc webTrust*(key: string; origins: openArray[string]) =
  ## The sites whose pages in the `webView` with `key` may call the app's
  ## functions (`webBind`) and get its events (`webEmit`), besides its own
  ## pages: "https://example.com", "http://localhost:5173" (a frame never
  ## may, nor any other site's page).
  let w = webOf(key)
  w.trusted.setLen(0)
  for o in origins: w.trusted.add originOf(o)

proc runIn(key, js: string) =
  let w = webs.getOrDefault(key, nil)
  if w == nil: return
  if w.shown: w.engRun(key, js) else: w.queue js

proc jsonJs(v: JsonNode): string =
  ## (JSON as a JavaScript value: no line ends it could not hold)
  ($v).multiReplace(("\u2028", "\\u2028"), ("\u2029", "\\u2029"))

proc answer(c: WebCall; kind: int; v: string) =
  runIn(c.key, "window.retro&&window.retro.__r&&window.retro.__r(" & $c.id & "," & $kind & "," & v & ")")

proc closed*(c: WebCall): bool =
  ## The call is answered, or its page is gone (another one shown, the view
  ## closed): nothing more reaches it.
  let w = webs.getOrDefault(c.key, nil)
  c.done or w == nil or w.pageGen != c.gen

proc reply*(c: WebCall; value: JsonNode = newJNull()) =
  ## The call's answer: its promise in the page is fulfilled with `value`.
  if c.closed: return
  c.done = true
  c.answer(0, jsonJs(value))

proc fail*(c: WebCall; message: string) =
  ## The call failed: its promise is rejected with an Error named "CallError"
  ## whose `message` is `message` and whose `method` is the function's name.
  if c.closed: return
  c.done = true
  c.answer(1, jsonJs(%message))

proc send*(c: WebCall; value: JsonNode) =
  ## One value of a stream: the page's `retro.stream` gets it (its callback);
  ## `finish` ends it.
  if not c.closed: c.answer(2, jsonJs(value))

proc finish*(c: WebCall) =
  ## The end of a stream (its promise fulfilled).
  c.reply()

proc webHandle*(name: string; handler: WebHandler) =
  ## What the app does when its pages call `name` (`retro.call(name,
  ## ...args)` or `retro.stream(name, args, onValue)` in their scripts):
  ## `handler` gets the call, answers it then or later. A handler that raises
  ## fails the call with its message. `webBind` makes one of a Nim proc.
  if handler == nil: webHandlers.del name else: webHandlers[name] = handler

proc webEmit*(key, event: string; value: JsonNode = newJNull()) =
  ## An event to the page of the `webView` with `key`, when it is one of the
  ## app's own (or trusted, `webTrust`): its `retro.on(event, f)` calls `f`
  ## with `value`.
  let w = webs.getOrDefault(key, nil)
  if w == nil or not trustedPage(w): return
  runIn(key, "window.retro&&window.retro.__e&&window.retro.__e(" & jsString(event) & "," &
             jsonJs(value) & ")")

proc webBroadcast*(event: string; value: JsonNode = newJNull()) =
  ## `webEmit` to every `webView`'s page.
  var keys: seq[string]
  for k in webs.keys: keys.add k
  for k in keys: webEmit(k, event, value)

proc takeCall(w: WebState; key, note: string) =
  ## (a call the page posted: "\6", the token, then its JSON)
  if w.token.len == 0 or not note.continuesWith(w.token, 1): return
  var j: JsonNode
  try: j = parseJson(note[1 + w.token.len .. ^1])
  except CatchableError: return
  if j.kind != JObject: return
  let a = j{"a"}
  let c = WebCall(key: key, name: j{"c"}.getStr, id: j{"i"}.getInt, gen: w.pageGen,
                  args: (if a != nil and a.kind == JArray: a else: newJArray()))
  if not trustedPage(w):
    c.fail("this page may not call the app: " & originOf(w.cur))
    return
  let h = webHandlers.getOrDefault(c.name, nil)
  if h == nil:
    c.fail("the app has no function \"" & c.name & "\"")
    return
  try: h(c)
  except CatchableError as e: c.fail(e.msg)

proc webBlockList*(hosts: openArray[string]; patterns: openArray[string] = [];
                   spared: openArray[string] = []) =
  ## What the system's engine refuses to fetch for every page, before it
  ## asks the network: the sites of `hosts` (and those under them:
  ## "doubleclick.net" blocks "ad.doubleclick.net") and the addresses
  ## `patterns` match, `*` any run of letters ("*://*.example.com/ads/*") --
  ## an ad blocker's list -- but nothing on the pages of the `spared` sites
  ## (and those under them). WebView2 and Android's WebView count what they
  ## refuse (`WebEvent.kept`); WebKit compiles the list into its content
  ## rules once. Views made after it get it: `webClose` the others.
  webNativeBlock(hosts, patterns, spared)
  if useSystemWebView:
    var rx: seq[string]
    for p in patterns: rx.add wildRegex(p)
    discard systemCall("web.block", @hosts.join("\n") & "\t" & rx.join("\n") & "\t" &
                                    @spared.join("\n"))

proc webSnapshot*(key: string): Bitmap =
  ## The latest picture of the page of the `webView` with `key`, as the
  ## system's engine drew it (nil before the first): taken now and then while
  ## it is shown, and by `webSnapshotNow`.
  webOf(key).snapshot

proc webSnapshotNow*(key: string) =
  ## A new picture of the page asked for: `webSnapshot` gives it once the
  ## engine has made it (a frame or a few later).
  let w = webOf(key)
  if w.shown: w.engSnap(key)

proc webClearData*() =
  ## Clears what the system's engine keeps of the pages it showed: cookies
  ## (the sign-ins), its cache of pages and pictures, and the sites' own
  ## storage (WebView2: cookies and the cache, through a page shown now).
  ## The kit's own engine keeps nothing.
  webNativeClearData()
  if useSystemWebView: discard systemCall("web.clear", "")

proc webZoom*(key: string; zoom: float) =
  ## The size of the page of the `webView` with `key`, text and pictures:
  ## 1.0 as it is (0.5 .. 3.0); the system's engine.
  let w = webOf(key)
  w.zoom = clamp(if zoom <= 0: 1.0 else: zoom, 0.5, 3.0)

# ---- a browser's: pages let go and brought back, find, each page's settings, rules (0.99.32) ----

var
  webEngineChosen* = ""
    ## (0.99.32) The engine of every `webView` not given one by name (`useWebEngine`).
  webRulesNow: seq[WebRule]
  webInjectNow: seq[WebInjection]

proc useWebEngine*(name: string) =
  ## (0.99.32) The registered engine (`registerWebEngine`, `webEngineNames`) that shows every
  ## `webView` not given one by `engineName` -- "gecko" once `retro_geckoview` registered it,
  ## "system" (or "") the system's. Pick it as the app starts: pages shown already stay with theirs
  ## until `webClose`.
  webEngineChosen = if name == "system": "" else: name

proc relaySet(key, name, value: string) =
  discard systemCall("web.set", key & "\t" & name & "\t" & value)

proc sendSetting(w: WebState; key, name, value: string) =
  case w.mode
  of wmRelay: relaySet(key, name, value)
  of wmNative:
    if w.engOf.setting != nil: w.engOf.setting(key, name, value)
  of wmKit: discard

proc webSetting*(key, name, value: string) =
  ## (0.99.32) A setting of the page of the `webView` with `key`, as its engine takes it (`webUserAgent`,
  ## `webDesktopMode`, `webForceDark`, `webProfile` are these): kept, sent each time it is made -- before its first
  ## `webView` too (0.99.61).
  let w = webOf(key)
  if w.settings.getOrDefault(name, "\0") == value: return     # (0.99.61: said each frame, it loaded the page each frame)
  w.settings[name] = value
  w.sendSetting(key, name, value)

proc webUserAgent*(key, agent: string) =
  ## (0.99.32) What the page's engine calls itself to sites ("" its own); the page is loaded again. Every
  ## engine of the system's (0.99.61: WebKitGTK, WebView2 and WKWebView too), and GeckoView. On Android its
  ## requests then carry no name of the app's package, and what Chromium says of itself beside the name goes with it.
  webSetting(key, "ua", agent)

proc webDefaultAgent*(): string =
  ## (0.99.61) What the system's web engine calls itself -- "Mozilla/5.0 ... Chrome/143.0.7499.12 ..." --, no page
  ## opened for it: Android's WebView, and WebKitGTK (its engine is started). "" where only a page can
  ## tell (`webRun(key, "navigator.userAgent")`), or no engine is there.
  if useSystemWebView: systemCall("web.agent", "") else: webNativeAgent()

proc webDesktopMode*(key: string; on: bool) =
  ## (0.99.32) The page asks for sites as a computer does -- their whole page, not the phone's --
  ## and lays it out at a computer's width (the page loaded again): a browser's "Desktop site", for who looks at the
  ## page. Android's WebView says the name a Chromium browser has on Linux (0.99.61: no trace left of the app's web
  ## view or its package) and GeckoView Firefox's; a computer's engine asks so already.
  webSetting(key, "desktop", if on: "1" else: "0")

proc webForceDark*(key: string; on: bool) =
  ## (0.99.32) The page made dark where it has no dark look of its own (Android 10 and later,
  ## GeckoView).
  webSetting(key, "dark", if on: "1" else: "0")

proc webProfile*(key, profile: string; private = false) =
  ## (0.99.32) The cookies and storage of the page kept with those of its `profile` -- a browser's
  ## space -- apart from the others'; `private`: none kept on the disk, gone as it closes. Before
  ## it is first shown. Where the engine can (`wcProfiles`, `wcPrivate`): GeckoView always,
  ## Android's WebView not (its cookies are the app's).
  webSetting(key, "profile", profile)
  if private: webSetting(key, "private", "1")

proc webAppKeysText*(): string =
  ## (0.99.33) The app's shortcuts (`webAppKeys`) as an Android web view is told them: each the
  ## system's key code and its Ctrl (1), Alt (2), Shift (4) and Meta (8) -- "46,1" -- a tab apart.
  for (k, m) in webAppKeysNow():
    let code = if systemRelays.nativeKeyOf != nil: systemRelays.nativeKeyOf(ord(k)) else: -1
    if code < 0: continue
    if result.len > 0: result.add '\t'
    result.add $code & "," & $(int(CtrlPressed in m) + 2 * int(AltPressed in m) + 4 * int(ShiftPressed in m) +
                               8 * int(GuiPressed in m))

proc webAppKeys*(keys: openArray[string]) =
  ## (0.99.33) Shortcuts that stay the app's while a page has the keyboard -- "Ctrl+L", "F9",
  ## "Ctrl+K": the engine keeps them from the page and the app has them as if it had the keys
  ## (`hotkeyPressed` sees them). WebKitGTK's, Android's WebView and GeckoView keep them; the
  ## others give the page every key.
  var list: seq[tuple[key: KeyCode; mods: set[Modifier]]]
  for s in keys:
    var mods: set[Modifier]
    let parts = s.split('+')
    var key = KeyNone
    for i, part in parts:
      let p = part.strip
      if i < parts.high:
        case p.toLowerAscii
        of "ctrl", "cmd", "command": mods.incl CtrlPressed
        of "alt", "option": mods.incl AltPressed
        of "shift": mods.incl ShiftPressed
        of "win", "super", "meta", "control": mods.incl (if p.toLowerAscii == "control": CtrlPressed else: GuiPressed)
        else: discard
      else:
        let want = case p
                   of "\\": "Backslash"
                   of "/": "Slash"
                   of ",": "Comma"
                   of ".": "Period"
                   of "[": "LeftBracket"
                   of "]": "RightBracket"
                   else: p
        for k in KeyCode:
          if k != KeyNone and cmpIgnoreCase(($k)[3 .. ^1], want) == 0: key = k
    if key != KeyNone: list.add (key, mods)
  setWebAppKeys(list)
  if useSystemWebView: discard systemCall("web.keys", webAppKeysText())

proc webSuspend*(key: string) =
  ## (0.99.32) The page let go of -- its engine's memory given back -- its history and its place in
  ## the page kept: a tab asleep. Shown again (`webView`, or `webRestore`), it comes back as it was.
  let w = webOf(key)
  if w.suspended: return
  w.suspended = true
  case w.mode
  of wmRelay:
    discard systemCall("web.suspend", key)
    w.shown = false
  of wmNative:
    if w.engOf.sleep != nil: w.engOf.sleep(key)          # (0.99.33: WebKitGTK's)
    elif w.engOf.setting != nil: w.engOf.setting(key, "sleep", "1")
    elif w.engOf.suspend != nil: w.engOf.suspend(key)
    w.shown = false
  of wmKit: discard
  if w.mode != wmKit: webRestSoon()

proc webRestore*(key: string) =
  ## (0.99.32) A page let go of (`webSuspend`) brought back now, before it is drawn -- its history
  ## and place as they were. Drawing it does it too.
  let w = webOf(key)
  if not w.suspended: return
  w.suspended = false
  if w.mode == wmNative and w.engOf.restore != nil: w.engOf.restore(key)
  ui.redraw = true

proc webSuspended*(key: string): bool =
  ## (0.99.32) The page is let go of (`webSuspend`), not shown since.
  key in webs and webs[key].suspended

proc webFind*(key, text: string; forward = true) =
  ## (0.99.32) Finds `text` in the page, each match marked, the next one (`forward`; else the one
  ## before) shown: called again with the same text, it goes on. How many and which:
  ## `WebEvent.findCurrent`, `findTotal`. "" clears them.
  let w = webOf(key)
  w.changedAt = ui.now
  if text.len == 0: (w.findCurrent, w.findTotal) = (0, 0)
  case w.mode
  of wmRelay: discard systemCall("web.find", key & "\t" & (if forward: "1" else: "0") & "\t" & text)
  of wmNative:
    if w.engOf.find != nil: w.engOf.find(key, text, forward)
  of wmKit: discard

proc webFindClear*(key: string) =
  ## (0.99.32) Find in page's marks taken away.
  webFind(key, "")

proc ruleText(r: WebRule): string =
  r.pattern & "\3" & ($r.action)[2 .. ^1].toLowerAscii & "\3" & r.to

proc webRules*(rules: openArray[WebRule]) =
  ## (0.99.32) A rule for each request every page makes, the first that matches deciding -- allowed
  ## (past the block list), blocked, or sent to another address (`wrRedirect`: a page's own
  ## address on Android's WebView, any request on GeckoView with its extension). With
  ## `webBlockList` beside it: the rules are asked first.
  webRulesNow = @rules
  if useSystemWebView:
    var l: seq[string]
    for r in rules: l.add ruleText(r)
    discard systemCall("web.rules", l.join("\2"))
  for x in webEngines():
    if x.e.rules != nil: x.e.rules(webRulesNow)

proc webInject*(items: openArray[WebInjection]) =
  ## (0.99.32) Scripts and styles put in the pages of their sites -- as each page begins
  ## (`atStart`: before its own scripts, where the engine can) or once it has loaded --, every page.
  webInjectNow = @items
  if useSystemWebView:
    var l: seq[string]
    for it in items:
      l.add it.site & "\3" & (if it.atStart: "1" else: "0") & "\3" &
            it.js.replace("\t", " ").replace("\2", " ") & "\3" & it.css.replace("\t", " ").replace("\2", " ")
    discard systemCall("web.inject", l.join("\2"))
  for x in webEngines():
    if x.e.inject != nil: x.e.inject(webInjectNow)

proc webCapabilities*(engineName = ""): set[WebCapability] =
  ## (0.99.32) What the engine called `engineName` (`webEngineNames`; "": the one `useWebEngine`
  ## picked, else the system's) can do here, now -- a browser shows only what it has.
  let name = if engineName.len > 0: engineName else: webEngineChosen
  if (name.len == 0 or name == "system") and useSystemWebView:
    for c in systemCall("web.caps", "").split(','):
      for k in WebCapability:
        if ($k)[2 .. ^1].toLowerAscii == c: result.incl k
    return
  for x in webEngines():
    if x.name == (if name.len == 0: "system" else: name):
      if x.e.available != nil and not x.e.available(): return
      if x.e.caps != nil: return x.e.caps()
      result.incl {wcSessions, wcZoom}    # (0.99.33: `show` takes its zoom, every engine)
      if x.name == "system": result.incl wcFileChooser   # (WebKitGTK's, WebView2's, WKWebView's own)
      if x.e.snap != nil: result.incl wcSnapshot
      if x.e.restore != nil or x.e.sleep != nil: result.incl wcSuspend
      if x.e.find != nil: result.incl wcFind
      if x.e.rules != nil: result.incl {wcIntercept, wcRedirect}
      if x.e.inject != nil: result.incl wcInject
      if x.e.setting != nil:
        result.incl wcUserAgent
        if not (defined(ios) and x.name == "system"): result.incl wcDesktopMode
      if x.e.frames != nil and x.e.frames(): result.incl wcInFrame
      return

proc follow(w: WebState; link: string; ev: var WebEvent) =
  ## A link clicked in a page the kit shows: another local page is shown
  ## here (Back returns), anything else goes to the system (the browser,
  ## mail...).
  var target = link
  let hashAt = target.find('#')
  if hashAt >= 0: target = target[0 ..< hashAt]
  let qAt = target.find('?')
  if qAt >= 0: target = target[0 ..< qAt]
  if target.len == 0: return
  let lower = target.toLowerAscii
  if ':' in lower and not lower.startsWith("file:") and
     not (target.len >= 3 and target[1] == ':' and target[2] in {'/', '\\'}):
    # (only the web, mail, a phone's, a map's -- not a script, a share, a handler: 0.89)
    if openLink(link): ev.opened = true
    return
  var path = localPath(target)
  if path.len == 0:
    let here = localPath(w.cur)
    let dir = if here.len > 0: here.parentDir else: getCurrentDir()
    path = dir / target
  path = path.normalizedPath
  if fileExists(path):
    w.history.add w.cur
    if w.history.len > 50: w.history.delete(0)
    w.cur = path
    ui.redraw = true

proc barIds(key: string): (Id, Id) =
  ## (the ids of the page's two scroll bars: the same every frame)
  let h = uint32(hash(key) and 0x0FFF_FFFF) shl 4
  (Id(h xor 0x9b10_0000'u32), Id(h xor 0x9b20_0000'u32))

proc barHeld(key: string): bool =
  ## (a scroll bar of the page is being dragged or held: it says where the
  ##  page is, not the page, which tells it a moment later)
  let (v, h) = barIds(key)
  ui.mouseDown and ui.active != 0 and
    ((ui.active.uint32 > v.uint32 and ui.active.uint32 <= v.uint32 + 5) or
     (ui.active.uint32 > h.uint32 and ui.active.uint32 <= h.uint32 + 5))

proc takeNote(w: WebState; key, n: string) =
  ## (what the page posted: a call to the app, its scroll, a script's answer,
  ##  else a message for the app)
  if n.len > 1 and n[0] == '\6':
    w.takeCall(key, n)                  # (a call to the app: `webHandle`)
    return
  if n.len > 1 and n[0] == '\7':
    # (where the page is scrolled, for the kit's scroll bars)
    let f = n[1 .. ^1].split(',')
    if f.len == 6:
      let held = barHeld(key)
      for i in 0 .. 5:
        if i > 1 or not held: w.sb[i] = (try: parseInt(f[i]) except ValueError: 0)
      w.sbAt = ui.now
    return
  if n.len > 2 and n[0] == '\1':
    # (a script's answer: "\1id\1" and {"ok": value} or {"error": text})
    let k = n.find('\1', 1)
    if n.startsWith("\1alone\1"):       # (0.99.52: `webVideoAlone`'s script: its size)
      let a = n[k + 1 .. ^1].split(' ')
      if a.len == 2: w.alone = ((try: parseInt(a[0]) except ValueError: 0), (try: parseInt(a[1]) except ValueError: 0))
      return
    if k > 1:
      var res = WebResult(id: (try: parseInt(n[1 ..< k]) except ValueError: 0))
      let body = n[k + 1 .. ^1]
      if body.startsWith("{\"error\":"):
        let a = body.find(':')
        res.error = body[a + 1 .. ^2].strip(chars = {'"'})
      elif body.startsWith("{\"ok\":"):
        res.value = body[6 .. ^2]
      w.results.add res
      return
  w.messages.add n

proc pageBars(w: WebState; key: string; r: Rect): Rect =
  ## The kit's scroll bars of the page (`webScrollBars`) at the right of `r`
  ## and at its bottom, where the page is bigger than the view; the room
  ## left for the view.
  result = r
  if not w.ownBars or w.sb[4] <= 0 or w.sb[5] <= 0: return
  let needV = w.sb[3] > w.sb[5] + 1
  let needH = w.sb[2] > w.sb[4] + 1
  if needV: result.w -= SbW
  if needH: result.h -= SbW
  if result.w < SbW * 3 or result.h < SbW * 3: return r
  let (vid, hid) = barIds(key)
  var x = w.sb[0]
  var y = w.sb[1]
  if needV:
    let bar = rect(result.x + result.w, result.y, SbW, result.h)
    let hi = w.sb[3] - w.sb[5]
    if mouseIn(bar) and ui.wheel != 0 and not ui.wheelUsed and canInput():
      ui.wheelUsed = true
      y = clamp(y - ui.wheel * 120, 0, hi)
    discard scrollbarAt(vid, bar, true, y, 0, hi, max(40, w.sb[5] - 40), step = 40)
  if needH:
    let bar = rect(result.x, result.y + result.h, result.w, SbW)
    discard scrollbarAt(hid, bar, false, x, 0, w.sb[2] - w.sb[4], max(40, w.sb[4] - 40),
                        step = 40)
  if needV and needH:
    fill(rect(result.x + result.w, result.y + result.h, SbW, SbW), th.face)
  if x != w.sb[0] or y != w.sb[1]:
    w.sb[0] = x
    w.sb[1] = y
    w.sbAt = ui.now
    w.engRun(key, "window.scrollTo(" & $x & "," & $y & ")")

proc webPlaceholder(r: Rect; w: WebState) =
  ## What shows where the system's view goes, under it (and while it is
  ## hidden by a menu or a dialog): the page as it was last seen, else its
  ## title.
  if w.snapshot != nil and w.snapshot.w > 0:
    # (at the size the engine drew it: stretched, its letters would blur)
    let s = max(1, pxScale)
    fill(r, th.field)
    pushClip(r)
    drawBitmap(rect(r.x, r.y, (w.snapshot.w + s - 1) div s, (w.snapshot.h + s - 1) div s),
               w.snapshot)
    popClip()
    return
  fill(r, th.field)
  box(r, th.edge)
  # (each drawn as it is, cut where it is kept: nothing made each frame -- 0.99.20)
  template say(t: string) =
    let line = ellipsizeKept(t, r.w - dp(16))
    text(r.x + (r.w - textWidth(line[])) div 2, r.y + (r.h - FontH) div 2, line[], th.gray)
  if w.progress < 100: say(keptText(w.progress, "Loading... " & $w.progress & "%"))
  elif w.title.len > 0: say(w.title)
  else: say(w.cur)

var relayFramesKnown = 0   # (Android: whether its pages can be drawn in the frame -- 1 yes, -1 no)

proc relayFrames(): bool =
  ## (0.99.19, Android) A page can be laid under the app's picture and its pixels copied from the
  ## window (Android 8 and later). (Asked of the platform's side once; a test's fake answers.)
  if relayFramesKnown == 0:
    relayFramesKnown = if systemCall("web.frames", "") == "1": 1 else: -1
  relayFramesKnown == 1

when androidApp:
  proc urHardwareBuffer(name: cstring; nn: cint; arg: cstring; na: cint): pointer
    {.importc: "uirelays_hardware_buffer", cdecl.}

proc relayBuffers(): bool =
  ## (0.99.21, Android) The page's pictures can come as HardwareBuffers the GPU reads in place:
  ## frames drawn by a Vulkan that reads them (Android 10 and later says so itself).
  when androidApp:
    if not drawnWithGpu() or gpuApi() != gaVulkan: return false
    let be = gpuBackend()
    be.video != nil and be.video(nil, Tex(0), default(array[6, float32]))
  else: false

proc dropBuffers(w: WebState) =
  ## (the HardwareBuffers' texture given back; its picture forgotten)
  if w.hbTex != Tex(0) and w.hbEpoch == gpuEpoch(): gpuBackend().freeTexture(w.hbTex)
  w.hbTex = Tex(0)
  w.hbW = 0
  w.hbH = 0
  w.hbVer = 0

proc webTexKey(key: string): uint64 = uint64(hash("webframe:" & key)) or 1'u64 shl 62

proc relayBufferPicture(w: WebState; key: string; page, vis: Rect): bool =
  ## (0.99.21, Android, Vulkan) The page drawn by Android into HardwareBuffers -- its root's own
  ## drawing, not the window's --, the newest read in place by Vulkan into a texture of the kit's
  ## and drawn over the page's place: no copy through the processor (PixelCopy, `getPixels`, the
  ## bytes to the native side and up to the GPU again before). False when none came in 3 seconds:
  ## the window's copies are asked for instead.
  when androidApp:
    if w.hbEpoch != gpuEpoch():
      # (the backend made again: its textures gone with it)
      w.hbTex = Tex(0)
      w.hbVer = 0
      w.hbEpoch = gpuEpoch()
    if ui.now - w.frameAt < 1000 or askJava(w.frameAsk, 1000) or w.hbVer == 0:
      let f = systemCall("web.hbTake", key)
      if f.startsWith("1\t") and not f.endsWith("\tsame"):
        let p = f.split('\t')
        let fw = (try: parseInt(p[1]) except ValueError: 0)
        let fh = (try: parseInt(p[2]) except ValueError: 0)
        let buf = urHardwareBuffer("web.buffer", cint(10), cstring(key), cint(key.len))
        if buf != nil and fw > 0 and fh > 0:
          let be = gpuBackend()
          if w.hbTex == Tex(0) or w.hbW != fw or w.hbH != fh:
            w.dropBuffers()
            w.hbTex = be.newTexture(fw, fh, tkTarget, nil)
            w.hbW = fw
            w.hbH = fh
            w.hbEpoch = gpuEpoch()
          if w.hbTex != Tex(0) and be.video(buf, w.hbTex, [0'f32, 0, 1, 0, 0, 1]):
            inc w.hbVer
            w.frameAt = ui.now
            gpuShowBackendTexture(webTexKey(key), w.hbTex, fw, fh)
            setReportFact("web in the frame", "HardwareBuffer " & $w.hbVer & ", " & $fw & "x" & $fh)
    if ui.now - w.frameAt < 1000: wakeIn(33)      # (it changes: looked at again soon)
    if w.hbVer > 0:
      let s = max(1, pxScale)
      pushClip(vis)
      drawGpuImage(webTexKey(key), rect(page.x * s, page.y * s, w.hbW, w.hbH), w.hbVer, smooth = false)
      popClip()
      return true
    ui.now - w.hbFrom < 3000
  else:
    discard (w, key, page, vis)
    false

proc relayPicture(w: WebState; key: string; page, vis: Rect) =
  ## (0.99.19, Android) The page laid under the app's picture, as with `under`, its copy drawn
  ## over its place -- until the first comes, the page itself shows through. Java is asked while
  ## the page changes, else when it says a copy came, or once a second. (0.99.21: with Vulkan, as
  ## HardwareBuffers read in place: `relayBufferPicture`.)
  if w.hbOn:
    if w.relayBufferPicture(key, page, vis): return
    # (none came: the window's copies, as before)
    w.hbOn = false
    w.dropBuffers()
    discard systemCall("web.frame", key & "\t1")
  block:
    if ui.now - w.frameAt < 1000 or askJava(w.frameAsk, 1000):
      let b = systemCall("web.picture", key & "\t" & $w.frameVer)
      if b.len >= 20 and b != "\0":
        template int32At(i: int): int = int(cast[ptr int32](unsafeAddr b[i])[])
        let fw = int32At(0)
        let fh = int32At(4)
        if fw > 0 and fh > 0 and b.len >= 20 + fw * fh * 4:
          if w.frame == nil or w.frame.w != fw or w.frame.h != fh:
            w.frame = newBitmap(fw, fh)
            w.frame.opaque = true
          copyMem(addr w.frame.px[0], unsafeAddr b[20], fw * fh * 4)
          changed(w.frame)
          w.frameVer = int32At(8)
          w.frameOff = point(int32At(12), int32At(16))
          w.frameAt = ui.now
          # (the report says it: where a framed page looks wrong, whether its copies come)
          setReportFact("web in the frame", "copy " & $w.frameVer & ", " & $fw & "x" & $fh)
    if ui.now - w.frameAt < 1000: wakeIn(33)      # (it changes: looked at again soon)
  if w.frame != nil:
    let s = max(1, pxScale)
    pushClip(vis)
    let fr = rect(vis.x + w.frameOff.x div s, vis.y + w.frameOff.y div s, (w.frame.w + s - 1) div s,
                  (w.frame.h + s - 1) div s)
    if w.radius > 0:
      masked(vis, w.radius): drawBitmap(fr, w.frame)
    else: drawBitmap(fr, w.frame)
    popClip()

proc framedView(w: WebState; key: string; page, vis: Rect) =
  ## (0.99.19) The page drawn in the app's frame: the engine renders it off the screen, its pictures
  ## drawn here as the kit's own -- under glass, clipped by a panel, under the app's menus --, and
  ## what the user does over it is given to it (presses, the wheel, keys and typing once it has
  ## the keyboard).
  let e = w.engOf
  let s = max(1, pxScale)
  let pw = max(1, page.w * s)
  let ph = max(1, page.h * s)
  let zoom = if w.zoom > 0: w.zoom else: 1.0
  if not w.shown or pw != w.rect.w or ph != w.rect.h or w.sent != w.asked or zoom != w.zoomSent:
    if not w.shown: w.shownAt = ui.now
    e.frame(key, pw, ph, w.asked, zoom * ui.k * float(s))
    w.shown = true
    w.rect = rect(0, 0, pw, ph)
    w.sent = w.asked
    w.zoomSent = zoom
  if framesPoll notin idlePollers: idlePollers.add framesPoll
  if e.picture(key, w.frame): w.frameAt = ui.now
  if w.frame != nil:
    pushClip(page)
    let fr = rect(page.x, page.y, (w.frame.w + s - 1) div s, (w.frame.h + s - 1) div s)
    if w.radius > 0:
      masked(page, w.radius):
        if w.frame.w < pw or w.frame.h < ph: fill(page, th.field)   # (a picture of the size before)
        drawBitmap(fr, w.frame)
    else:
      if w.frame.w < pw or w.frame.h < ph: fill(page, th.field)
      drawBitmap(fr, w.frame)
    popClip()
  else: webPlaceholder(page, w)
  # (what the user does over it: the page's pixels)
  let id = idOfLabel("web:", key)
  let hit = interact(id, vis)
  let at = point((ui.mx - page.x) * s, (ui.my - page.y) * s)
  let mods = ui.mods
  template give(k: WebInputKind; b = 0) =
    e.input(key, WebInput(kind: k, x: at.x, y: at.y, button: b, mods: mods))
  let held = ui.active == id
  if hit.hover or held:
    if not w.frameIn or at != w.framePt:
      e.input(key, WebInput(kind: wiMove, x: at.x, y: at.y, button: (if held and ui.mouseDown: 1 else: 0),
                            mods: mods))
      w.framePt = at
      w.frameIn = true
  elif w.frameIn:
    give(wiLeave)
    w.frameIn = false
  if held and ui.pressed:
    if not w.frameFocus:
      give(wiFocus)
      w.frameFocus = true
    give(wiDown, 1)
  if hit.clicked or (held and ui.released): give(wiUp, 1)
  if hit.hover and ui.rpressed and not ui.menuKey:
    give(wiDown, 3)
    give(wiUp, 3)
  if hit.hover and ui.mpressed:
    give(wiDown, 2)
    give(wiUp, 2)
  if hit.hover and not ui.wheelUsed and (ui.wheel != 0 or ui.wheelX != 0):
    # (a notch up is the page's content down: GDK's and the browsers' sign)
    var dx = float(ui.wheelX)
    var dy = -float(ui.wheel)
    if ShiftPressed in mods and ui.wheelX == 0:
      dx = -float(ui.wheel)
      dy = 0
    e.input(key, WebInput(kind: wiWheel, x: at.x, y: at.y, dx: dx, dy: dy, mods: mods))
    ui.wheelUsed = true
  if (hit.hover or held) and not ui.panUsed and (ui.panX != 0 or ui.panY != 0):
    # (a finger's drag scrolls the page as the wheel would: its pixels, a notch some 50 of them)
    e.input(key, WebInput(kind: wiWheel, x: at.x, y: at.y, dx: -float(ui.panX * s) / 50,
                          dy: -float(ui.panY * s) / 50, mods: mods))
    ui.panUsed = true
  if hit.focused:
    ui.takesText = true
    if not w.frameFocus:
      give(wiFocus)
      w.frameFocus = true
    if ui.key != KeyNone and not ui.keyUsed:
      e.input(key, WebInput(kind: wiKey, key: ui.key, mods: mods))
      ui.keyUsed = true
    if ui.typed.len > 0:
      e.input(key, WebInput(kind: wiText, text: ui.typed, mods: mods))
  elif w.frameFocus:
    give(wiBlur)
    w.frameFocus = false

proc webFallback(r: Rect; url: string; ev: var WebEvent) =
  ## A page on the web where the kit has no browser engine: the address and
  ## a button that opens it in the browser.
  fill(r, th.field)
  box(r, th.edge)
  let gh = dp(32)
  let lines = wrapLines(url, r.w - dp(24))
  let need = gh + dp(8) + FontH * (2 + min(3, lines.len) + 2) + dp(12) + CtrlH
  var y = r.y + max(dp(6), (r.h - need) div 2)
  if r.h > need:
    # (0.99.51: a line globe in the newer looks, not 3.1's page of pixels)
    let globe = if uiLook in {lookClassic, lookGloss}: retroOr(pxWeb, nfGlobe) else: "\u{F059F}"
    image(r.x + (r.w - gh) div 2, y, glyphIcon(globe, th.text, gh))
    y += gh + dp(8)
  let head = "This page is on the web"
  drawLabel(r.x + (r.w - textWidth(head, true)) div 2, y, head, th.text, bold = true)
  y += FontH + dp(4)
  for k, line in lines:
    if k >= 3: break
    text(r.x + (r.w - textWidth(line)) div 2, y, line, th.link)
    y += FontH
  y += dp(4)
  for line in wrapLines("It opens in your browser. (Inside the app on Android.)",
                        r.w - dp(24)):
    text(r.x + (r.w - textWidth(line)) div 2, y, line, th.gray)
    y += FontH
  y += dp(8)
  let label = "&Open in your browser"
  let bw = max(dp(150), labelWidth(label) + dp(if uiLook in {lookClassic, lookGloss}: 24 else: 40))
  if y + CtrlH <= r.y + r.h:
    pushFrame(rect(r.x + (r.w - bw) div 2, y, bw, CtrlH))
    if button(label, w = bw):
      if openUrl(url): ev.opened = true
    discard popFrame()

proc keepSet(s: var string; v: string) {.inline.} =
  ## (a text of the kept event set only when it changed: not copied each frame)
  if s != v: s = v

template roundedIf(r: Rect; radius: float; body: untyped) =
  ## (`body` drawn through `r`'s corners rounded `radius`; as it is when 0)
  if radius > 0:
    masked(r, radius): body
  else: body

proc emptied(wev: var WebEvent) =
  ## (a kept event at a frame's start: what happens in one frame emptied, the texts kept)
  wev.progress = 0
  wev.loading = false
  wev.canGoBack = false
  wev.canGoForward = false
  wev.link.setLen(0)
  wev.opened = false
  wev.back = false
  wev.native = false
  wev.messages.setLen(0)
  wev.results.setLen(0)
  wev.blocked.setLen(0)
  wev.asked.setLen(0)
  wev.downloads.setLen(0)
  wev.kept = 0
  wev.fullscreen = false
  wev.hidden = false
  wev.ready = false
  wev.windows.setLen(0)
  wev.windowKeys.setLen(0)
  wev.menu.shown = false

proc takeState(w: WebState; key: string) =
  ## (what the engine says of the page since it was last asked, into `w`)
  let st = w.engTake(key)
  if (st.url.len > 0 and st.url != w.cur) or
     ((st.url.len > 0 or st.title.len > 0) and st.title != w.title) or
     st.progress != w.progress or st.notes.len > 0:
    w.changedAt = ui.now
  if st.url.len > 0 and st.url != w.cur:
    w.cur = st.url
    w.alone = (0, 0)                   # (another page: its video with it)
    inc w.pageGen                      # (the calls of the page before: closed)
  # (0.99.21: an engine may give its address and title only after they changed -- both ""
  # while they stay: WebKitGTK's)
  if (st.url.len > 0 or st.title.len > 0) and st.title != w.title: w.title = st.title
  w.progress = st.progress
  w.canBack = st.canBack
  w.canForward = st.canForward
  if st.backOut: w.backOut = true
  w.kept += st.kept
  w.fullscreen = st.fullscreen
  if st.gone:
    # (its engine went, the app stayed: the page made afresh -- shown, allowed, framed again;
    # not a fourth time within a minute: an engine that crashes as it starts -- the
    # emulator's, every 35 seconds -- is let be)
    w.goneTimes = if ui.now - w.goneAt < 60_000: w.goneTimes + 1 else: 1
    w.goneAt = ui.now
    if w.goneTimes <= 3:
      w.shown = false
      w.hostsSent = false
      w.permitSent = false
      w.frameSent = false
      w.zoomSent = 0
      ui.redraw = true
  for n in st.notes: w.takeNote(key, n)
  for b in st.blocked:
    let l = b.toLowerAscii
    if l.startsWith("http:") or l.startsWith("https:"): w.blocked.add b
    elif openLink(b): discard         # (mail, phone, maps: their apps; nothing else)
  for p in st.asked:
    if p notin w.refused: w.refused.add p
  for d in st.downloads: w.downloads.add d
  # (0.99.33: the app's shortcuts the page kept for it: pressed as if the app had the keys)
  for k in st.appKeys:
    let (key, mods) = webAppKeyAt(k)
    if key != KeyNone:
      feedEvent(Event(kind: KeyDownEvent, key: key, mods: mods))
      feedEvent(Event(kind: KeyUpEvent, key: key, mods: mods))
  if st.snapshot != nil: w.snapshot = st.snapshot
  # (0.99.32: what a browser needs to know)
  if st.favicon.len > 0 and st.favicon != w.favicon: w.favicon = st.favicon
  if st.security != wsUnknown: w.security = st.security
  for i, u in st.windows:
    w.windows.add u
    w.windowKeys.add (if i < st.windowKeys.len: st.windowKeys[i] else: "")
  if st.aloneTold: w.alone = st.alone
  if st.menu.shown: w.menu = st.menu
  if st.findTotal != 0 or st.findCurrent != 0: (w.findCurrent, w.findTotal) = (st.findCurrent, st.findTotal)

proc giveEvent(w: WebState; key: string; wev: var WebEvent) =
  ## (what the page did since it was last given, into the event the app reads)
  keepSet(wev.url, w.cur)
  keepSet(wev.title, w.title)
  wev.progress = w.progress
  wev.loading = w.progress < 100
  wev.canGoBack = w.canBack
  wev.canGoForward = w.canForward
  wev.back = w.backOut
  wev.native = true
  swap(wev.messages, w.messages)
  swap(wev.results, w.results)
  swap(wev.blocked, w.blocked)
  swap(wev.asked, w.refused)
  swap(wev.downloads, w.downloads)
  wev.kept = w.kept
  w.kept = 0
  wev.fullscreen = w.fullscreen
  keepSet(wev.favicon, w.favicon)
  wev.security = w.security
  swap(wev.windows, w.windows)
  swap(wev.windowKeys, w.windowKeys)
  wev.alone = w.alone
  wev.menu = w.menu
  w.menu.shown = false
  wev.findCurrent = w.findCurrent
  wev.findTotal = w.findTotal
  w.backOut = false
  if not wev.loading and w.cur.len > 0 and w.cur != w.readyFor:
    # (a page loaded: said once; a muted view's new page muted again)
    w.readyFor = w.cur
    wev.ready = true
    if w.muted != 0:
      if not useSystemWebView and w.mode == wmNative and w.engOf.mute != nil:
        discard w.engOf.mute(key, w.muted == 1)
      discard webRun(key, muteScript(w.muted == 1))

proc webViewIn(w: WebState; wev: var WebEvent; url: string; height: int; key: string;
               engine: WebEngine; under: bool; engineName: string; inFrame: bool; radius = 0.0) =
  ## (`webView`'s work, its event `w.ev`: the frame's parts emptied, the texts kept)
  wev.emptied()
  let r = place(0, if height < 0: fillH() else: height, fill = true)
  # who shows it
  # (0.99.18: `engineName`, a registered engine's -- `registerWebEngine` -- where it can show one)
  var eng = 0
  if engineName.len > 0 and engineName != "system":
    for i, x in webEngines():
      if x.name == engineName and (x.e.available == nil or x.e.available()):
        eng = i
        break
  let mode = if eng > 0: wmNative
             elif useSystemWebView and engine != weKit: wmRelay
             elif engine == weSystem and (webNativeAvailable() or (inFrame and webNativeFrames())): wmNative
             else: wmKit
  w.radius = max(0.0, radius)
  # (0.99.42: a run with no window of its own -- RETRO_SNAPSHOT's -- draws its pages in its frame;
  # 0.99.44: WebKitGTK's page with round corners, in the frame, drawn through them)
  let framed = (inFrame or headlessFrames or (w.radius > 0 and WebRoundsInFrame)) and
               ((mode == wmNative and webEngines()[eng].e.frames != nil and
                 webEngines()[eng].e.frames()) or (mode == wmRelay and relayFrames()))
  if mode != w.mode or (mode == wmNative and eng != w.eng) or framed != w.framed:
    if w.shown: w.engHide(key)                 # (by the engine that showed it)
    if w.frameSent and not framed and w.mode == wmRelay: discard systemCall("web.frame", key & "\t0")
    w.framed = framed
    w.frame = nil
    w.hbOn = false
    w.dropBuffers()
    w.frameIn = false
    w.frameFocus = false
    w.frameSent = false
    w.frameVer = 0
    w.eng = eng
    w.shown = false
    w.mode = mode
    w.sent = ""
    w.hostsSent = false
    # (the page asked, afresh: not the address the other engine went on to)
    w.cur = w.asked
    w.history.setLen(0)
    w.title = ""
    w.progress = if mode != wmKit: 0 else: 100
    w.snapshot = nil
    w.permitSent = false
    # (0.99.61, Rate Monitor's 42: a setting made before the first `webView` -- its name, a computer's pages --
    # was kept and never sent)
    for name, value in w.settings: w.sendSetting(key, name, value)
  if url != w.asked:
    w.asked = url
    w.cur = url
    w.history.setLen(0)
    w.title = ""
    w.snapshot = nil
    w.progress = if w.mode != wmKit: 0 else: 100
  w.drawn = ui.frameNo
  if w.suspended: webRestore(key)          # (0.99.32: a page asleep, drawn: back as it was)
  let underNow = (under or w.framed) and w.mode == wmRelay   # (0.99.19: a framed page lies under too)
  if underNow != w.under or not w.underSent:
    if w.mode == wmRelay and (underNow or w.underSent):
      discard systemCall("web.under", key & "\t" & (if underNow: "1" else: "0"))
      if w.shown: w.engHide(key)          # (shown again where it goes now)
      w.shown = false
    w.under = underNow
    w.underSent = true
  if w.mode != wmKit:
    let page = w.pageBars(key, r)
    # only the part of it on screen; hidden under the app's menus and dialogs -- or, under the
    # app's drawing, shown with them over it
    let vis = intersect(page, clipRect())
    let away = vis.w <= 0 or vis.h <= 0
    # (0.99.3: over the app's drawing on Android, laid under its picture all the same -- its place
    # left clear, what a menu or a dialog draws over it shown: it stays, never hidden for them)
    # (0.99.52: an engine's whose view the kit lays out -- GeckoView's -- the same, and with `under` nothing drawn
    # where it is: its place was filled over the hole it is seen through, and hidden for a menu or a dialog)
    let laid = w.mode == wmNative and w.engOf.place != nil          # (0.99.32)
    let inPic = viewsInPicture() and (w.mode == wmRelay or laid)
    if laid:
      if not (under and inPic): webPlaceholder(page, w)
      w.engOf.place(key, vis, under)
    elif w.framed and w.mode == wmNative: w.framedView(key, page, vis)
    elif w.under:
      underView(keptText(key, "web:" & key), vis)
      if w.framed: w.relayPicture(key, page, vis)
    else:
      webPlaceholder(page, w)
      if inPic: overView(keptText(key, "web:" & key), vis)
      else: viewNode(keptText(key, "web:" & key), vis)
    # (0.99.61, Rate Monitor's 38: a page scrolled away with scripts run in it -- they waited until it was seen
    # again. Shown beside the window while they are: the engine loads and runs it as any)
    let apart = away and not laid and not w.framed and ui.inertDepth == 0 and
                w.runAt > 0 and ui.now - w.runAt < 15_000
    var covered = (away and not apart) or (not w.under and not w.framed and (ui.inertDepth > 0 or (not inPic and
                  ui.dialogTop != 0 and ui.curDialog != ui.dialogTop)))
    # (0.99.48: a menu, a drop-down over it left open in its view -- the page alive round it --, with
    # the room of its shadow; the picture of the page shows at its corners. A dialog: hidden, as before)
    var holes: seq[Rect]
    if not covered and not w.under and not w.framed and not inPic:
      template open(q: Rect) =
        if q.w > 0 and q.h > 0 and meets(q, vis):
          let e = intersect(rect(q.x - dp(10), q.y - dp(6), q.w + dp(20), q.h + dp(18)), vis)
          let d = rect((e.x - vis.x) * pxScale, (e.y - vis.y) * pxScale, e.w * pxScale, e.h * pxScale)
          # (none over another: a view masked by the even-odd rule would show there)
          let from0 = holes.len
          holes.add d
          for i in 0 ..< from0:
            let had = holes[i]
            holes.minusRect(from0, had)
          var k = from0
          for i in from0 ..< holes.len:
            if holes[i].w > 0 and holes[i].h > 0:
              holes[k] = holes[i]
              inc k
          holes.setLen(k)
      if ui.popup != 0: open(ui.popupRect)
      if ui.popup != 0: open(ui.popupRect2Now)
      open(ui.overlay)
      open(ui.overlayNow)
      if holes.len > 0 and (w.mode != wmNative or w.noCut or w.engOf.cut == nil or not w.shown): covered = true
      elif (holes != w.holes or (holes.len > 0 and w.cutFor != w.rect)) and w.shown and w.mode == wmNative:
        if w.engOf.cut(key, w.rect.w, w.rect.h, holes):
          w.holes = holes
          w.cutFor = w.rect
        else:
          w.noCut = true
          covered = holes.len > 0
    wev.hidden = away or covered
    if covered:
      w.wasCovered = true
      if w.shown:
        # (the page as it is now, drawn in its place while it is hidden)
        if ui.now - w.shownAt >= 300: w.engSnap(key)
        let st = w.engTake(key)
        if st.snapshot != nil: w.snapshot = st.snapshot
        for n in st.notes: w.takeNote(key, n)
        w.engHide(key)
        w.shown = false
    elif w.wasCovered:
      # (shown again a frame later: a menu or dialog opened in this frame is
      #  drawn after the view, and it would flash over it)
      w.wasCovered = false
      ui.redraw = true
    else:
      let sv = if w.under or inPic: onScreenRect(vis) else: vis
      let dr = if apart: rect(-page.w * pxScale - 64, 0, max(1, page.w * pxScale), max(1, page.h * pxScale))
               else: rect(sv.x * pxScale, sv.y * pxScale, sv.w * pxScale, sv.h * pxScale)
      let zoom = if w.zoom > 0: w.zoom else: 1.0
      # (the address the app asked: a page the engine went on to is not loaded
      #  again when the view only moves)
      # (a page framed off the screen -- WebKitGTK's -- is shown by `framedView`; Android's framed
      # page lies under the app's picture, shown here as any)
      if not (w.framed and w.mode == wmNative) and
         (not w.shown or dr != w.rect or w.sent != w.asked or zoom != w.zoomSent):
        webRestAt = 0
        if not w.shown:
          w.shownAt = ui.now
          # (0.99.51, Ramsa TV's 4: a frame of 32 ms had no name for most of it)
          profiled("system: a web view made, or shown again"): w.engShow(key, dr, w.asked)
        else: w.engShow(key, dr, w.asked)
        w.shown = true
        w.rect = dr
        w.sent = w.asked
      if w.mode == wmRelay and w.radius != w.radiusSent:
        # (0.99.44, Ramsa TV's 10: Android's view clipped to its rounded corners)
        discard systemCall("web.round", key & "\t" & $int(round(w.radius * float(pxScale))))
        w.radiusSent = w.radius
      if w.framed and w.mode == wmRelay and not w.frameSent:
        # (0.99.19: its copies, once Java has the page)
        # (0.99.21: with Vulkan, the page's own drawing as HardwareBuffers -- Java answers "2"
        # where it can, Android 10 and later --, else copies of the window)
        let hb = relayBuffers()
        let ans = systemCall("web.frame", key & (if hb: "\t1\thb" else: "\t1"))
        w.frameSent = ans == "1" or ans == "2"
        w.hbOn = ans == "2"
        if w.hbOn: w.hbFrom = ui.now
      if not w.hostsSent and (w.hosts.len > 0 or w.mode == wmNative): w.engAllow(key)
      if w.pending.len > 0:
        for js in w.pending: w.engRun(key, js)
        w.pending.setLen(0)
      if w.permitSet and not w.permitSent: w.engPermit(key)
      # (a picture of the page now and then, for when it is hidden: engines
      #  that give it later)
      # (when it did something since the last; else every 10 seconds, for what
      #  moves by itself)
      # (0.99.33: an engine that tells: when it did something only -- one asked every 10 seconds
      # took a picture of a page at rest)
      let told = w.engTold()
      if w.mode == wmNative and not w.framed and not inPic and w.progress >= 100 and ui.now - w.shownAt >= 300 and
         ((ui.now - w.snapAt > 2000 and w.changedAt > w.snapAt) or
          (told < 0 and ui.now - w.snapAt > 10000)):
        w.engSnap(key)
      # what the page does by itself (links followed, its title, loading,
      # what its scripts post)
      # (closer while it scrolls -- the kit's scroll bar follows it -- and
      #  while it loads or has just done something; a page at rest less often)
      # (0.99.33: an engine that tells -- WebKitGTK's, Android's -- taken when it said a page
      # changed, and every 5 seconds: a page at rest costs no frame)
      let quiet = told >= 0 and not w.downloading()
      let every = if w.ownBars and ui.now - w.sbAt < 500: 30
                  elif quiet: 5000
                  elif w.progress < 100 or ui.now - w.changedAt < 3000: 100
                  elif ui.now - w.changedAt < 10_000: 250
                  else: 1000
      if (told >= 0 and told != w.toldSeen) or ui.now - w.polledAt >= every or ui.now < w.polledAt:
        w.polledAt = ui.now
        w.toldSeen = told
        w.takeState(key)
      # (what the engine says is looked at often while the page moves, then
      # once a second: a page at rest costs a frame a second, not four)
      # (0.99.33: one that tells wakes the app itself; 5 seconds the most it waits)
      wakeIn(every)
    w.giveEvent(key, wev)
    ui.lastRect = r
    return
  # the kit shows it itself (it runs no scripts): a `webRun` waiting is answered now, an error that
  # says so (0.99.43: Rate Monitor's 25 waited for an answer that never came -- a run with no X
  # server, WebKitGTK's page the kit's own)
  for js in w.pending:
    const mark = "post('\\u0001"
    let a = js.find(mark)
    if a >= 0:
      let b = js.find("\\u0001", a + mark.len)
      let id = if b > a: (try: parseInt(js[a + mark.len ..< b]) except ValueError: 0) else: 0
      if id > 0:
        wev.results.add WebResult(id: id, error: "no script runs here: the page is drawn by the " &
          "kit's own engine (" & webEngineMissing() & ")")
  w.pending.setLen(0)
  wev.progress = 100
  template cur: untyped = w.cur      # (not a copy of it each frame)
  # (0.99.44: its corners rounded, `radius`, the kit's own page drawn through them)
  roundedIf(r, w.radius):
    if cur.startsWith("html:"):
      if w.kitFor != cur:                # (its HTML and title read when it changed, not each frame)
        w.kitFor = cur
        w.kitHtml = cur[5 .. ^1]
        w.kitTitle = htmlTitle(w.kitHtml)
      pushFrame(rect(r.x, r.y, r.w, r.h))
      let ev = htmlView(w.kitHtml, height = r.h, key = keptText(key, "web:" & key))
      discard popFrame()
      keepSet(wev.title, w.kitTitle)
      if ev.link.len > 0:
        wev.link = ev.link
        w.follow(ev.link, wev)
    elif isWeb(cur):
      webFallback(r, cur, wev)
      keepSet(wev.title, cur)
    else:
      let path = localPath(cur)
      if path.len == 0 or not fileExists(path):
        pushFrame(rect(r.x, r.y, r.w, r.h))
        discard htmlView("<h3>This page is not there</h3><p>" & htmlEscape(cur) & "</p>",
                         height = r.h, key = keptText(key, "web:" & key))
        discard popFrame()
      else:
        let text = w.pageText(path)
        let ext = path.splitFile.ext.toLowerAscii
        pushFrame(rect(r.x, r.y, r.w, r.h))
        var ev: HtmlEvent
        const readsMarkdown = not leftOut("markdown")   # (not called: not in the program)
        if readsMarkdown and ext in [".md", ".markdown"]:
          when readsMarkdown:
            let m = markdownView(text, height = r.h, baseDir = path.parentDir,
                                 key = keptText(hash(key) !& hash(path), "web:" & key & ":" & path))
            ev.link = m.link
            wev.title = path.extractFilename
        elif ext in [".html", ".htm", ".xhtml", ".xht", ""]:
          ev = htmlView(text, baseDir = path.parentDir, height = r.h,
                        key = keptText(hash(key) !& hash(path), "web:" & key & ":" & path))
          wev.title = htmlTitle(text)
          if wev.title.len == 0: wev.title = path.extractFilename
        else:
          ev = htmlView("<pre>" & htmlEscape(text) & "</pre>", height = r.h,
                        key = keptText(hash(key) !& hash(path), "web:" & key & ":" & path))
          wev.title = path.extractFilename
        discard popFrame()
        if ev.link.len > 0:
          wev.link = ev.link
          w.follow(ev.link, wev)
  keepSet(wev.url, w.cur)
  wev.canGoBack = w.history.len > 0
  ui.lastRect = r

proc webView*(url: string; height = -1; key = ""; engine = webEngine;
              under = false; engineName = webEngineChosen; inFrame = false;
              radius = 0.0): lent WebEvent {.discardable.} =
  ## A web page in the window, `height` pixels high (-1: the room left).
  ## `url` is "https://...", a "file://" address or a path, or "html:" and
  ## the HTML itself; giving another address shows that page. `engine`
  ## chooses who shows it (`webEngine`, $RETRO_WEB: the kit's own on
  ## desktops, the system's in an Android app).
  ##
  ## The system's engine (`weSystem`; the default in an Android app) is the
  ## browser the system has -- Android's WebView, WebView2 on Windows,
  ## WKWebView on macOS and iOS, WebKitGTK on Linux and BSD when it is
  ## installed -- placed over the widget: scripts, forms, video; links are
  ## followed in it, Back and Forward (`webGoBack`, `webGoForward`) go through
  ## its history. Its scripts talk to the app: `retro.post(text)` comes in
  ## `messages`; `webPost` sends one to them (a `retro` event on `window`),
  ## `webRun` runs a script and its answer comes in `results`. `webAllow`
  ## keeps it to some hosts, `webZoom` sizes it. An "html:" page comes from the app's
  ## address -- "https://" and its package in an Android app, its bundle identifier or
  ## `webPageBase` in WKWebView: the Referer YouTube's embedded player asks for -- and in an
  ## Android app plays its media without a tap on it (a website waits for one). It is hidden
  ## while a menu or a dialog of the app is over it, and when the widget is not drawn; while it
  ## has the keyboard, keys go to it (a click on the app takes them back).
  ## Android apps need the INTERNET permission (`retroapk
  ## --permission:INTERNET`). Where there is no engine it is the kit's own.
  ## While you make the app, $RETRO_WEB_TOOLS=1 offers the engine's
  ## developer tools (Inspect Element; Safari's Web Inspector for WKWebView).
  ##
  ## The kit's own engine shows local pages itself (`htmlView`: no scripts,
  ## no network; links to other local pages are followed, others open in
  ## the browser), and pages on the web get a button that opens them in the
  ## browser.
  ##
  ## `under` (0.99, Android's engine): the page goes under the app's drawing instead of over it --
  ## a part of the app's own layout: what the app draws after `webView` (its own bar, buttons, a
  ## card) is drawn on the page, a menu or a dialog over it leaves it shown, and a press no
  ## control of the app takes there goes to the page, its scrolls and taps with it; the
  ## on-screen keyboard types into its boxes (`underView`).
  ##
  ## `engineName` (0.99.18): an engine registered by that name (`registerWebEngine`) shows it --
  ## a package's CEF or WPE WebKit --, where it can (`WebEngineProcs.available`); "" or "system":
  ## as `engine` says.
  ##
  ## `inFrame` (0.99.19): the page drawn in the app's frame, where the engine can
  ## (`WebEngineProcs.frames`: WebKitGTK on Linux, in a window off the screen; Android 8 and later,
  ## the page laid under the app's picture and copied as it draws): its pictures drawn as the kit's
  ## own -- under glass, in a panel that scrolls, moved by an animation, under the app's menus with
  ## nothing hidden --, the presses, the wheel and the keys over it given to it. Where it cannot,
  ## the system's view as without it. On macOS and Windows (0.99.20) by the system's snapshots of
  ## the page, with `webFramesBySnapshot = true`: about ten pictures a second, the user's presses
  ## and typing given to it as its own events.
  ##
  ## `radius` (0.99.44): its corners rounded that many logical pixels -- a trailer in a rounded
  ## card: Android's view clipped to them; WebKitGTK's page drawn in the frame through them (as
  ## `inFrame`); a page in the frame anywhere. WebView2's and WKWebView's views over the window
  ## keep square corners (`inFrame` with `webFramesBySnapshot` rounds them).
  ##
  ## (0.99.21) Its event is kept with the view and given, not made each frame: its address and
  ## title not copied while they stay the same. `let ev {.cursor.} = webView(...)` reads it where
  ## it is kept (where the app changes things before it is done with it, a plain `let` is a copy:
  ## two texts a frame); it holds until the next `webView` of that key.
  let w = webOf(key)
  w.drawnAt = ui.now
  webViewIn(w, w.ev, url, height, key, engine, under, engineName, inFrame, radius)
  w.ev

proc webEvents*(key: string): lent WebEvent {.discardable.} =
  ## (0.99.52) What happened in the page of the `webView` with `key`, one not drawn this frame -- a tab behind
  ## the one shown: its title, the sound it plays, a window it asked for, a download that goes on. Asked
  ## each frame, as `webView` is drawn; drawn too, this is what `webView` gave. An engine that says when a
  ## page changed (Android's, GeckoView, WebKitGTK) wakes the app for it; the others are looked at once a
  ## second.
  ##
  ## .. code-block:: nim
  ##   for tab in tabs:
  ##     if tab.key != shown:
  ##       let ev {.cursor.} = webEvents(tab.key)
  ##       for i, url in ev.windows: openTab(url, key = ev.windowKeys[i])
  let w = webOf(key)
  if w.drawn != ui.frameNo and w.newsAt != ui.frameNo:
    w.newsAt = ui.frameNo
    w.ev.emptied()
    if w.mode != wmKit and (w.cur.len > 0 or w.asked.len > 0) and not w.suspended:
      let told = w.engTold()
      let every = if w.downloading(): 250 elif told >= 0: 5000 else: 1000
      if (told >= 0 and told != w.toldSeen) or ui.now - w.polledAt >= every or ui.now < w.polledAt:
        w.polledAt = ui.now
        w.toldSeen = told
        w.takeState(key)
      wakeIn(every)
      w.giveEvent(key, w.ev)
  w.ev

const aloneScript = """(function(on){
var S=window.__retroAlone||(window.__retroAlone={up:[]});
var css={display:'block',visibility:'visible',opacity:'1',position:'fixed',inset:'0',width:'100%',height:'100%',
'min-width':'0','min-height':'0','max-width':'none','max-height':'none',margin:'0',padding:'0',border:'0',
'border-radius':'0',transform:'none',translate:'none',scale:'none',rotate:'none','clip-path':'none',filter:'none',
transition:'none',animation:'none','object-fit':'contain',background:'#000','z-index':'2147483647'};
function back(){while(S.up.length){var u=S.up.pop(),e=u[0];try{e.hidePopover()}catch(x){}
if(u[1]===null)e.removeAttribute('style');else e.setAttribute('style',u[1]);
if(u[2]===null)e.removeAttribute('popover');else e.setAttribute('popover',u[2])}}
function lone(e){S.up.push([e,e.getAttribute('style'),e.getAttribute('popover')]);
for(var k in css)e.style.setProperty(k,css[k],'important');
if(e.showPopover){e.setAttribute('popover','manual');try{e.showPopover()}catch(x){e.removeAttribute('popover')}}}
var best=null,most=0,way=[];
function look(w,over){var d;try{d=w.document}catch(x){return}if(!d)return;
d.querySelectorAll('video').forEach(function(v){var r=v.getBoundingClientRect();if(v.readyState<1||r.width<60)return;
var n=r.width*r.height*(v.paused||v.ended?1:10);if(n>most){most=n;best=v;way=over}});
d.querySelectorAll('iframe').forEach(function(f){try{if(f.contentDocument)look(f.contentWindow,over.concat([f]))}catch(x){}})}
back();if(on){look(window,[]);if(best){way.forEach(lone);lone(best)}}
window.retro&&window.retro.post('\u0001alone\u0001'+(on&&best?best.videoWidth+' '+best.videoHeight:'0 0'));
})"""

proc webVideoAlone*(key: string; on = true) =
  ## (0.99.52) The page's video alone, over all of its `webView` -- the one that plays, the largest -- and the
  ## page as it was again (`on` false): for the app's small window (`pictureInPicture`), or a video that
  ## goes on in a corner of the app when its tab is left. Draw that `webView` small, and it is the video that
  ## is small. Its size comes in `WebEvent.alone` (0, 0: the page has none, or it is back). The page's full
  ## screen is not used: no press is needed, and what holds the video cannot cut it. GeckoView shows one in a
  ## frame of any site; the others in the page's own and in its frames of the same site.
  let w = webOf(key)
  if w.mode == wmNative and w.engOf.alone != nil:
    w.engOf.alone(key, on)
    return
  webRun(key, aloneScript & "(" & (if on: "true" else: "false") & ")")

