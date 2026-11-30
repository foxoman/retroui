## Citations and a bibliography for a book or a paper set in the kit's layout (0.90): sources
## (books, articles, chapters, web pages, theses) read from BibTeX (.bib) and RIS (.ris) files or
## entered, cited in the text -- "(Al Isaiee, 2026, p. 4)", "[3]" -- and listed at the end in the
## style a school or a journal asks for: APA, MLA, Chicago (author-date), Harvard, IEEE. The
## titles that a style sets in italics are marked as such (`BibPart.italic`).
##
## .. code-block:: nim
##   let srcs = parseBibtex(readFile("refs.bib"))
##   echo citeText(srcs[0], csApa, page = "12")        # (Knuth, 1984, p. 12)
##   for e in bibliography(srcs, csApa): echo plainEntry(e)
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, algorithm, json]

type
  BibKind* = enum
    ## What a source is.
    skBook = "Book", skArticle = "Article", skChapter = "Chapter", skWeb = "Web Page",
    skThesis = "Thesis", skReport = "Report", skOther = "Other"

  BibSource* = object
    ## A work cited.
    key*: string               ## its short name (BibTeX's key): how the text cites it
    kind*: BibKind
    authors*: seq[string]      ## "Last, First" each
    editors*: seq[string]
    title*: string
    container*: string         ## the journal, the book a chapter is in, the web site
    publisher*, place*: string
    year*: string
    volume*, issue*, pages*, edition*: string
    url*, doi*, accessed*: string
    school*: string            ## a thesis's university, a report's institution

  CiteStyle* = enum
    ## How citations and the bibliography are written.
    csApa = "APA", csMla = "MLA", csChicago = "Chicago", csHarvard = "Harvard", csIeee = "IEEE"

  BibPart* = tuple[text: string; italic: bool]
    ## A piece of a bibliography's entry: its text, set in italics or not.

# ---- reading -------------------------------------------------------------------------------------------

proc splitNames(s: string): seq[string] =
  for a in s.split(" and "):
    let n = a.strip.replace("{", "").replace("}", "")
    if n.len == 0: continue
    if ',' in n: result.add n
    else:
      # ("First Last" made "Last, First")
      let parts = n.splitWhitespace
      if parts.len > 1: result.add parts[^1] & ", " & parts[0 ..< ^1].join(" ")
      else: result.add n

proc unbrace(s: string): string =
  result = s.strip
  if result.len >= 2 and ((result[0] == '{' and result[^1] == '}') or (result[0] == '"' and result[^1] == '"')):
    result = result[1 .. ^2]
  result = result.replace("{", "").replace("}", "").replace("\\&", "&").replace("--", "–").replace("\n", " ")
  result = result.replace("\\", "")             # (TeX's commands: their names kept, \TeX as TeX)
  while "  " in result: result = result.replace("  ", " ")

proc parseBibtex*(text: string): seq[BibSource] =
  ## The entries of a BibTeX file (@book, @article, @inproceedings, @incollection, @online, @misc,
  ## @phdthesis, @mastersthesis, @techreport); its @string and @comment left out.
  var i = 0
  while true:
    let at = text.find('@', i)
    if at < 0: break
    let open = text.find('{', at)
    if open < 0: break
    let kind = text[at + 1 ..< open].strip.toLowerAscii
    # (the entry: to its closing brace, the braces inside counted)
    var depth = 0
    var j = open
    while j < text.len:
      if text[j] == '{': inc depth
      elif text[j] == '}':
        dec depth
        if depth == 0: break
      inc j
    let body = text[open + 1 ..< min(j, text.len)]
    i = j + 1
    if kind in ["string", "comment", "preamble"]: continue
    var s = BibSource(kind: case kind
                         of "book", "booklet": skBook
                         of "article": skArticle
                         of "incollection", "inbook", "inproceedings", "conference": skChapter
                         of "online", "webpage", "electronic": skWeb
                         of "phdthesis", "mastersthesis", "thesis": skThesis
                         of "techreport", "report": skReport
                         else: skOther)
    let comma = body.find(',')
    s.key = (if comma >= 0: body[0 ..< comma] else: body).strip
    # (its fields: name = {value} or "value" or a number, commas between)
    var k = comma + 1
    while k > 0 and k < body.len:
      let eq = body.find('=', k)
      if eq < 0: break
      let name = body[k ..< eq].strip(chars = Whitespace + {','}).toLowerAscii
      var v = eq + 1
      while v < body.len and body[v] in Whitespace: inc v
      var e = v
      if v < body.len and body[v] == '{':
        var dd = 0
        while e < body.len:
          if body[e] == '{': inc dd
          elif body[e] == '}':
            dec dd
            if dd == 0: break
          inc e
        inc e
      elif v < body.len and body[v] == '"':
        e = body.find('"', v + 1) + 1
        if e <= 0: e = body.len
      else:
        while e < body.len and body[e] != ',': inc e
      let value = unbrace(body[v ..< min(e, body.len)])
      case name
      of "author": s.authors = splitNames(value)
      of "editor": s.editors = splitNames(value)
      of "title": s.title = value
      of "journal", "booktitle", "journaltitle", "howpublished":
        if s.container.len == 0 or name != "howpublished": s.container = value
      of "publisher": s.publisher = value
      of "address", "location": s.place = value
      of "year": s.year = value
      of "date": (if s.year.len == 0: s.year = value[0 ..< min(4, value.len)])
      of "volume": s.volume = value
      of "number", "issue": s.issue = value
      of "pages": s.pages = value
      of "edition": s.edition = value
      of "url": s.url = value
      of "doi": s.doi = value
      of "urldate": s.accessed = value
      of "school", "institution", "organization": s.school = value
      else: discard
      k = e
      while k < body.len and body[k] != ',': inc k
      inc k
    result.add s

proc parseRis*(text: string): seq[BibSource] =
  ## The records of a RIS file (what reference managers and libraries export): TY ... ER.
  var s = BibSource()
  var open = false
  for raw in text.splitLines:
    let line = raw.strip(leading = false)
    if line.len < 2: continue
    let tag = line[0 ..< 2]
    let value = if line.len > 6: line[6 .. ^1].strip else: ""
    case tag
    of "TY":
      s = BibSource(kind: case value
                       of "BOOK": skBook
                       of "JOUR", "MGZN", "NEWS": skArticle
                       of "CHAP", "CONF", "CPAPER": skChapter
                       of "ELEC", "WEB", "BLOG": skWeb
                       of "THES": skThesis
                       of "RPRT": skReport
                       else: skOther)
      open = true
    of "AU", "A1": s.authors.add splitNames(value)
    of "ED", "A2": s.editors.add splitNames(value)
    of "TI", "T1": s.title = value
    of "JO", "JF", "T2", "BT": (if s.container.len == 0: s.container = value)
    of "PB": s.publisher = value
    of "CY": s.place = value
    of "PY", "Y1", "DA": (if s.year.len == 0: s.year = value[0 ..< min(4, value.len)])
    of "VL": s.volume = value
    of "IS": s.issue = value
    of "SP": s.pages = value & s.pages
    of "EP": s.pages = (if s.pages.len > 0: s.pages & "–" else: "") & value
    of "ET": s.edition = value
    of "UR": s.url = value
    of "DO": s.doi = value
    of "Y2": s.accessed = value
    of "ID": s.key = value
    of "ER":
      if open:
        if s.key.len == 0:
          s.key = (if s.authors.len > 0: s.authors[0].split(',')[0].strip else: "source") & s.year
        result.add s
      open = false
    else: discard

proc toJson*(s: BibSource): JsonNode =
  ## A source as JSON (kept with a document, or in a list of one's own).
  %*{"key": s.key, "kind": $s.kind, "authors": s.authors, "editors": s.editors, "title": s.title,
     "container": s.container, "publisher": s.publisher, "place": s.place, "year": s.year, "volume": s.volume,
     "issue": s.issue, "pages": s.pages, "edition": s.edition, "url": s.url, "doi": s.doi,
     "accessed": s.accessed, "school": s.school}

proc sourceOf*(j: JsonNode): BibSource =
  ## A source kept as JSON (`toJson`).
  if j == nil or j.kind != JObject: return
  for k in BibKind:
    if $k == j{"kind"}.getStr: result.kind = k
  result.key = j{"key"}.getStr
  for a in j{"authors"}.getElems: result.authors.add a.getStr
  for a in j{"editors"}.getElems: result.editors.add a.getStr
  result.title = j{"title"}.getStr
  result.container = j{"container"}.getStr
  result.publisher = j{"publisher"}.getStr
  result.place = j{"place"}.getStr
  result.year = j{"year"}.getStr
  result.volume = j{"volume"}.getStr
  result.issue = j{"issue"}.getStr
  result.pages = j{"pages"}.getStr
  result.edition = j{"edition"}.getStr
  result.url = j{"url"}.getStr
  result.doi = j{"doi"}.getStr
  result.accessed = j{"accessed"}.getStr
  result.school = j{"school"}.getStr

# ---- writing -------------------------------------------------------------------------------------------

proc last(n: string): string = n.split(',')[0].strip
proc firstNames(n: string): string = (if ',' in n: n.split(',', 1)[1].strip else: "")
proc initials(n: string): string =
  var parts: seq[string]
  for w in firstNames(n).replace("-", " ").splitWhitespace: parts.add w[0] & "."
  parts.join(" ")

proc citeNames(s: BibSource; style: CiteStyle): string =
  ## (the authors as a citation in the text names them)
  let a = s.authors
  if a.len == 0: return (if s.title.len > 0: s.title else: s.key)
  case style
  of csMla:
    if a.len == 1: last(a[0]) elif a.len == 2: last(a[0]) & " and " & last(a[1]) else: last(a[0]) & " et al."
  else:
    if a.len == 1: last(a[0])
    elif a.len == 2: last(a[0]) & (if style == csApa: " & " else: " and ") & last(a[1])
    else: last(a[0]) & " et al."

proc citeText*(s: BibSource; style: CiteStyle; number = 0; page = ""): string =
  ## A citation in the text: "(Al Isaiee, 2026, p. 4)" (APA), "(Al Isaiee 4)" (MLA), "(Al Isaiee
  ## 2026, 4)" (Chicago), "(Al Isaiee 2026, p. 4)" (Harvard), "[3]" (IEEE: `number`, its place in
  ## the bibliography).
  let y = if s.year.len > 0: s.year else: "n.d."
  case style
  of csApa: "(" & citeNames(s, style) & ", " & y & (if page.len > 0: ", p. " & page else: "") & ")"
  of csMla: "(" & citeNames(s, style) & (if page.len > 0: " " & page else: "") & ")"
  of csChicago: "(" & citeNames(s, style) & " " & y & (if page.len > 0: ", " & page else: "") & ")"
  of csHarvard: "(" & citeNames(s, style) & " " & y & (if page.len > 0: ", p. " & page else: "") & ")"
  of csIeee: "[" & $max(1, number) & (if page.len > 0: ", p. " & page else: "") & "]"

proc authorList(a: seq[string]; style: CiteStyle): string =
  case style
  of csApa, csHarvard:
    var parts: seq[string]
    for n in a: parts.add last(n) & (if initials(n).len > 0: ", " & initials(n) else: "")
    if parts.len == 1: parts[0]
    elif parts.len > 1: parts[0 ..< ^1].join(", ") & (if style == csApa: ", & " else: " and ") & parts[^1]
    else: ""
  of csMla:
    if a.len == 1: a[0]
    elif a.len == 2: a[0] & ", and " & firstNames(a[1]) & " " & last(a[1])
    elif a.len > 2: a[0] & ", et al."
    else: ""
  of csChicago:
    var parts = @[a[0]]
    for n in a[1 .. ^1]: parts.add (firstNames(n) & " " & last(n)).strip
    if parts.len == 1: parts[0]
    else: parts[0 ..< ^1].join(", ") & ", and " & parts[^1]
  of csIeee:
    var parts: seq[string]
    for n in a: parts.add (initials(n) & " " & last(n)).strip
    if parts.len <= 2: parts.join(" and ") else: parts[0 ..< ^1].join(", ") & ", and " & parts[^1]

proc dot(s: string): string =
  ## (a part ended with one full stop)
  if s.len == 0: "" elif s[^1] in {'.', '?', '!'}: s else: s & "."

proc bibEntry*(s: BibSource; style: CiteStyle; number = 0): seq[BibPart] =
  ## BibSource `s` as its bibliography entry in `style` (`number`: its place, for IEEE).
  let y = if s.year.len > 0: s.year else: "n.d."
  let who = if s.authors.len > 0: authorList(s.authors, style) else: ""
  let isPart = s.kind in {skArticle, skChapter, skWeb}
  template add(t: string; it = false) =
    if t.len > 0: result.add (t, it)
  let link = if s.doi.len > 0: "https://doi.org/" & s.doi elif s.url.len > 0: s.url else: ""
  case style
  of csApa, csHarvard:
    add(if who.len > 0: dot(who) & " " else: "")
    add(if style == csApa: "(" & y & "). " else: y & ". ")
    if isPart:
      add(dot(s.title) & " ")
      add(s.container, true)
      if s.volume.len > 0:
        add(", ")
        add(s.volume, style == csApa)
      add(if s.issue.len > 0: "(" & s.issue & ")" else: "")
      add(if s.pages.len > 0: ", " & s.pages else: "")
      add(". ")
    else:
      add(s.title, true)
      add(if s.edition.len > 0: " (" & s.edition & " ed.)" else: "")
      add(". ")
      add(if s.school.len > 0: dot(s.school) & " " else: "")
      add(if style == csHarvard and s.place.len > 0: s.place & ": " else: "")
      add(if s.publisher.len > 0: dot(s.publisher) & " " else: "")
    add(link)
  of csMla:
    add(if who.len > 0: dot(who) & " " else: "")
    if isPart:
      add("“" & dot(s.title) & "” ")
      add(s.container, true)
      add(if s.volume.len > 0: ", vol. " & s.volume else: "")
      add(if s.issue.len > 0: ", no. " & s.issue else: "")
      add(", " & y)
      add(if s.pages.len > 0: ", pp. " & s.pages else: "")
      add(". ")
    else:
      add(dot(s.title), true)
      add(" ")
      add(if s.publisher.len > 0: s.publisher & ", " else: "")
      add(dot(y) & " ")
    add(if link.len > 0: dot(link) else: "")
  of csChicago:
    add(if who.len > 0: dot(who) & " " else: "")
    add(dot(y) & " ")
    if isPart:
      add("“" & dot(s.title) & "” ")
      add(s.container, true)
      add(if s.volume.len > 0: " " & s.volume else: "")
      add(if s.issue.len > 0: " (" & s.issue & ")" else: "")
      add(if s.pages.len > 0: ": " & s.pages else: "")
      add(". ")
    else:
      add(dot(s.title), true)
      add(" ")
      add(if s.place.len > 0: s.place & ": " else: "")
      add(if s.publisher.len > 0: dot(s.publisher) & " " else: "")
    add(if link.len > 0: dot(link) else: "")
  of csIeee:
    add("[" & $max(1, number) & "] ")
    add(if who.len > 0: who & ", " else: "")
    if isPart:
      add("“" & s.title & ",” ")
      add(s.container, true)
      add(if s.volume.len > 0: ", vol. " & s.volume else: "")
      add(if s.issue.len > 0: ", no. " & s.issue else: "")
      add(if s.pages.len > 0: ", pp. " & s.pages else: "")
      add(", " & dot(y))
    else:
      add(s.title, true)
      add(if s.edition.len > 0: ", " & s.edition & " ed" else: "")
      add(". ")
      add(if s.place.len > 0: s.place & ": " else: "")
      add(if s.publisher.len > 0: s.publisher & ", " else: "")
      add(dot(y))
    add(if link.len > 0: " " & link else: "")
  # (no space left at its end)
  while result.len > 0 and result[^1].text.strip.len == 0: result.setLen(result.len - 1)
  if result.len > 0: result[^1].text = result[^1].text.strip(leading = false)

proc plainEntry*(e: seq[BibPart]): string =
  ## An entry's text, its italics left out.
  for p in e: result.add p.text

proc sortKey(s: BibSource): string =
  (if s.authors.len > 0: s.authors[0].toLowerAscii else: s.title.toLowerAscii) & " " & s.year

proc bibliography*(sources: openArray[BibSource]; style: CiteStyle): seq[seq[BibPart]] =
  ## The bibliography of `sources`: by the authors' names (IEEE: in the order given -- the order
  ## they are first cited -- numbered).
  var list = @sources
  if style != csIeee: list.sort(proc (a, b: BibSource): int = cmp(sortKey(a), sortKey(b)))
  for i, s in list: result.add bibEntry(s, style, i + 1)

proc bibliographyTitle*(style: CiteStyle; arabic = false): string =
  ## The heading a style puts over it: "References", "Works Cited", "Bibliography".
  if arabic: return "المراجع"
  case style
  of csApa, csIeee, csHarvard: "References"
  of csMla: "Works Cited"
  of csChicago: "Bibliography"
