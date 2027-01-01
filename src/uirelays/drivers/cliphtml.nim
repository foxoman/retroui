## (0.99.62) HTML on the clipboard: Windows' "HTML Format" made and read, and what a program of X or Wayland gives as
## text/html -- UTF-8, or the UTF-16 some give -- as UTF-8.

proc pad10(n: int): string =
  result = $n
  while result.len < 10: result = "0" & result

proc cfHtmlOf*(html: string): string =
  ## `html` -- a page's or a piece of one -- as Windows' "HTML Format": its header says at which byte the page and the piece
  ## begin and end.
  const
    before = "<html><body>\r\n<!--StartFragment-->"
    after = "<!--EndFragment-->\r\n</body></html>"
    headLen = len("Version:0.9\r\nStartHTML:0000000000\r\nEndHTML:0000000000\r\n" &
                  "StartFragment:0000000000\r\nEndFragment:0000000000\r\n")
  let a = headLen + before.len
  "Version:0.9\r\nStartHTML:" & pad10(headLen) & "\r\nEndHTML:" & pad10(a + html.len + after.len) &
    "\r\nStartFragment:" & pad10(a) & "\r\nEndFragment:" & pad10(a + html.len) & "\r\n" & before & html & after

proc numberAfter(s, key: string): int =
  ## (the number a header has after `key`, -1 none)
  result = -1
  var at = -1
  for i in 0 .. min(s.len, 1024) - key.len:
    var same = true
    for k in 0 ..< key.len:
      if s[i + k] != key[k]:
        same = false
        break
    if same:
      at = i + key.len
      break
  if at < 0: return
  while at < s.len and s[at] in {'0' .. '9'} and result < 100_000_000:
    result = max(result, 0) * 10 + ord(s[at]) - ord('0')
    inc at

proc htmlOfCf*(s: string): string =
  ## The piece of HTML in Windows' "HTML Format" -- all of its page when it says no piece; "" when its numbers lie outside it.
  var a = numberAfter(s, "StartFragment:")
  var b = numberAfter(s, "EndFragment:")
  if a < 0 or b < a:
    a = numberAfter(s, "StartHTML:")
    b = numberAfter(s, "EndHTML:")
  b = min(b, s.len)
  if a < 0 or b <= a: return ""
  result = s[a ..< b]
  while result.len > 0 and result[^1] == '\0': result.setLen(result.len - 1)

proc addUtf8(s: var string; c: int) =
  if c < 0x80: s.add char(c)
  elif c < 0x800:
    s.add char(0xC0 or c shr 6)
    s.add char(0x80 or c and 0x3F)
  elif c < 0x10000:
    s.add char(0xE0 or c shr 12)
    s.add char(0x80 or c shr 6 and 0x3F)
    s.add char(0x80 or c and 0x3F)
  else:
    s.add char(0xF0 or c shr 18)
    s.add char(0x80 or c shr 12 and 0x3F)
    s.add char(0x80 or c shr 6 and 0x3F)
    s.add char(0x80 or c and 0x3F)

proc htmlText*(s: string): string =
  ## What came as text/html, as UTF-8: UTF-16 (its mark first, or every other byte a zero) made so, a mark and the zeros at
  ## the end left out.
  let marked = s.len >= 2 and (s[0] == '\xFF' and s[1] == '\xFE' or s[0] == '\xFE' and s[1] == '\xFF')
  let wide = marked or s.len >= 4 and s[1] == '\0' and s[3] == '\0' and s[0] != '\0' and s[2] != '\0'
  if wide:
    let big = marked and s[0] == '\xFE'
    template unit(k: int): int =
      (if big: ord(s[k]) shl 8 or ord(s[k + 1]) else: ord(s[k + 1]) shl 8 or ord(s[k]))
    var i = if marked: 2 else: 0
    while i + 1 < s.len:
      var c = unit(i)
      i += 2
      if c == 0: break
      if c in 0xD800 .. 0xDBFF and i + 1 < s.len and unit(i) in 0xDC00 .. 0xDFFF:
        c = 0x10000 + (c - 0xD800) shl 10 + (unit(i) - 0xDC00)
        i += 2
      elif c in 0xD800 .. 0xDFFF: c = 0xFFFD
      result.addUtf8 c
  else:
    result = if s.len >= 3 and s[0] == '\xEF' and s[1] == '\xBB' and s[2] == '\xBF': s[3 .. ^1] else: s
    while result.len > 0 and result[^1] == '\0': result.setLen(result.len - 1)
