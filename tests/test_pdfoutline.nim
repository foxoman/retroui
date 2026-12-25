## 0.99.49: a PDF's outline read (`outline`, from Waraq): what the kit's own writer puts in a file comes
## back, and every form other programs write it in -- a place on a page (XYZ, FitH, FitR, a page's number),
## a name of one (a tree of names, an old file's dictionary), an action, a web address --, titles in
## UTF-16, UTF-8 and PDF's own encoding, a turned page, a file that points back at itself.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, math, os]
import retroui/[pdf, pdfread, pdfview]

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

# ---- the kit's own ----------------------------------------------------------------------------------------

var d = newPdf("A book")
for i in 0 .. 3: discard d.addPage(A5)
d.bookmarks = @[PdfBookmark(title: "Chapter 1", page: 1, top: 0, level: 0),
                PdfBookmark(title: "Its first part", page: 2, top: 120, level: 1),
                PdfBookmark(title: "الفصل الثاني", page: 3, top: 0, level: 0),
                PdfBookmark(title: "Deeper", page: 4, top: 300, level: 1),
                PdfBookmark(title: "Deeper still", page: 4, top: 400, level: 2)]
let dir = getTempDir() / "retro-pdfoutline-test"
createDir(dir)
d.save(dir / "book.pdf")
let mine = openPdf(readFile(dir / "book.pdf")).outline
check mine.len == 5, "the kit's own file: its five entries"
for i, b in d.bookmarks:
  check mine[i].title == b.title and mine[i].page == b.page - 1 and mine[i].level == b.level and
        abs(mine[i].y - float(b.top)) < 1, "... " & $i & ": its title, page, level and place"
check openPdfView(dir / "book.pdf").outline == mine, "`openPdfView` has it too"
removeDir(dir)
var plain = newPdf("Nothing")
discard plain.addPage(A5)
plain.save(getTempDir() / "retro-plain.pdf")
check openPdf(readFile(getTempDir() / "retro-plain.pdf")).outline.len == 0, "a file with no outline: none"
removeFile(getTempDir() / "retro-plain.pdf")

# ---- every other form ---------------------------------------------------------------------------------------

proc file(parts: varargs[string]): string =
  ## (objects 1, 2, 3...: no table of where they are -- the reader looks for them)
  result = "%PDF-1.7\n"
  for i, p in parts: result.add $(i + 1) & " 0 obj\n" & p & "\nendobj\n"
  result.add "trailer << /Root 1 0 R >>\n"
let forms = file(
  "<< /Type /Catalog /Pages 2 0 R /Outlines 6 0 R /Names << /Dests 20 0 R >> /Dests << /old [4 0 R /Fit] >> >>",
  "<< /Type /Pages /Kids [3 0 R 4 0 R 5 0 R] /Count 3 /MediaBox [0 0 200 400] >>",
  "<< /Type /Page /Parent 2 0 R >>",
  "<< /Type /Page /Parent 2 0 R /Rotate 90 >>",
  "<< /Type /Page /Parent 2 0 R /CropBox [10 20 110 220] >>",
  "<< /Type /Outlines /First 7 0 R /Last 16 0 R /Count 10 >>",
  "<< /Title (XYZ) /Dest [3 0 R /XYZ 30 350 0] /Next 8 0 R /First 9 0 R /Count 1 >>",
  "<< /Title (\xFE\xFF\x06\x27\x06\x44\xD8\x3D\xDE\x00) /Dest [3 0 R /FitH 100] /Next 10 0 R /First 9 0 R /Count -1 >>",
  "<< /Title (Under) /Dest (named) >>",
  "<< /Title (Turned \x85 \x8Dso\x8E) /Dest [4 0 R /XYZ 30 350 null] /Next 11 0 R >>",
  "<< /Title (\xEF\xBB\xBFCropped é) /A << /S /GoTo /D [5 0 R /FitR 20 30 40 200] >> /Next 12 0 R >>",
  "<< /Title (By number) /Dest [2 /Fit] /Next 13 0 R >>",
  "<< /Title (Old name) /Dest /old /Next 14 0 R >>",
  "<< /Title (Web) /A << /S /URI /URI (https://www.foxoman.net) >> /Next 15 0 R >>",
  "<< /Title (Only words) /Next 16 0 R >>",
  "<< /Title (Back to the first) /Dest [99 0 R /Fit] /Next 7 0 R >>",
  "null", "null", "null",
  "<< /Kids [21 0 R 20 0 R] >>",
  "<< /Names [(a) [3 0 R /Fit] (named) 22 0 R] /Limits [(a) (named)] >>",
  "<< /D [5 0 R /XYZ 60 120 2] >>")
let o = openPdf(forms).outline
var got: seq[string]
for e in o: got.add repeat('.', e.level) & e.title & " p" & $e.page & " " & $int(round(e.x)) & "," & $int(round(e.y)) & (if e.open: " open" else: "")
proc has(i: int; s, what: string) = check i < got.len and got[i] == s, what & ": " & (if i < got.len: got[i] else: "nothing")
has 0, "XYZ p0 30,50 open", "a place, from the page's top"
has 1, ".Under p2 50,100", "a name of one, in the tree of names, under its chapter; a cropped page"
has 2, "ال😀 p0 0,300", "a title in UTF-16, past its first plane too; closed"
has 3, "Turned – “so” p1 350,30", "PDF's own letters; a page turned a quarter"
has 4, "Cropped é p2 10,20", "an action that goes there, UTF-8 by its mark"
has 5, "By number p2 0,0", "a page by its number"
has 6, "Old name p1 0,0", "an old file's names; a turned page's top"
has 7, "Web p-1 0,0", "a web address: no page"
check o[7].url == "https://www.foxoman.net", "... its address"
has 8, "Only words p-1 0,0", "a heading that goes nowhere"
has 9, "Back to the first p-1 0,0", "a page that is not there: none"
check o.len == 10, "a file that points back at itself is read once (" & $o.len & ")"

# (damaged ones: whatever is in them, it ends and does not crash)
var n = 0
for cut in countup(20, forms.len - 1, 37):
  try: n += openPdf(forms[0 ..< cut] & "\ntrailer << /Root 1 0 R >>\n").outline.len
  except PdfError: discard
var seed = 12345
for k in 0 ..< 400:
  var s = forms
  for j in 0 .. 3:
    seed = int((int64(seed) * 1103515245 + 12345) and 0x7FFFFFFF)
    s[seed mod s.len] = char((seed shr 8) and 255)
  try: n += openPdf(s).outline.len
  except PdfError: discard
check n > 100, "cut short and damaged files: read as far as they go (" & $n & " entries)"
echo "test_pdfoutline: ", passed, " checks passed"
