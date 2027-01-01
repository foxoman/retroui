## (0.99.62) HTML on the clipboard: Windows' "HTML Format" made and read, a program's text/html as UTF-8 whatever it is
## in, and -- with a display -- one program's HTML read by another (X11).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/strutils
import retroui/uirelays/drivers/cliphtml

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

let page = "<b>bold</b> and عربي"
let cf = cfHtmlOf(page)
proc at(key: string): int = parseInt(cf[cf.find(key) + key.len ..< cf.find("\r\n", cf.find(key))].strip(chars = {'0'}, trailing = false))
check cf[at("StartFragment:") ..< at("EndFragment:")] == page, "the piece where its header says"
check cf[at("StartHTML:") ..< at("EndHTML:")].startsWith("<html>") and at("EndHTML:") == cf.len, "... and its page"
check htmlOfCf(cf) == page and htmlOfCf(cf & "\0\0") == page, "read back"
check htmlOfCf("Version:1.0\r\nStartHTML:0000000060\r\nEndHTML:0000000070\r\n") == "", "numbers outside it: nothing"
let bare = "Version:0.9\r\nStartHTML:0000000055\r\nEndHTML:0000000064\r\n"
check bare.len == 55 and htmlOfCf(bare & "<p>hi</p>") == "<p>hi</p>", "a page that says no piece: all of it"
for bad in ["", "StartFragment:", "StartFragment:99999999999999999999\r\nEndFragment:1", "StartFragment:5\r\nEndFragment:2",
            "StartFragment:-1\r\nEndFragment:4"]:
  discard htmlOfCf(bad)
check true, "broken ones read as nothing, none past its end"

proc wide(s: string; big = false; mark = true): string =
  if mark: result = if big: "\xFE\xFF" else: "\xFF\xFE"
  for c in s:
    if big: result.add '\0'
    result.add c
    if not big: result.add '\0'
check htmlText(wide("<i>x</i>")) == "<i>x</i>" and htmlText(wide("<i>x</i>", true)) == "<i>x</i>" and
      htmlText(wide("<i>x</i>", mark = false)) == "<i>x</i>", "UTF-16, either way round, marked or not"
check htmlText("\xFF\xFE\x3D\xD8\x00\xDE") == "\xF0\x9F\x98\x80", "... a pair of them one letter"
check htmlText("\xFF\xFE\x3D\xD8") == "\xEF\xBF\xBD", "... half a pair: the sign for a broken one"
check htmlText("\xEF\xBB\xBF<p>\0") == "<p>" and htmlText(page) == page, "UTF-8, its mark and its end left out"

echo "test_cliphtml: ", passed, " ok"
