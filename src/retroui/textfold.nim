## Text made ready to be found the way people type it: `foldedText` lowers the letters of every
## script, takes the accents off Latin letters (é, ü, ç, the Turkish ş, ğ and dotless ı, written
## either as one letter or as a letter and its accent, as macOS keeps names), and writes Arabic
## either way -- with or without harakat and the Quran's marks, tatweel, hamza's seats (أ إ آ ٱ as
## ا, ؤ as و, ئ as ي), ى as ي and ة as ه. So "sarki" finds "Şarkı", "cafe" finds "Café" and "مدرسه"
## finds "مَدْرَسَة". `foldedHas` asks it of a name.
##
## ```nim
## let q = foldedText("sarki")
## echo foldedHas("Şarkı.mp3", q)          # true
## ```
##
## No other module: a file manager's search and a list's filter take it without the text engine.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, unicode]

proc arabicLeftOut*(c: int): bool =
  ## Left out when Arabic is matched as written either way: the harakat and the Quran's marks (all
  ## combining marks of the Arabic block), tatweel.
  c in 0x0610 .. 0x061A or c in 0x064B .. 0x065F or c == 0x0670 or c in 0x06D6 .. 0x06DC or
    c in 0x06DF .. 0x06E4 or c in 0x06E7 .. 0x06E8 or c in 0x06EA .. 0x06ED or c in 0x08D3 .. 0x08FF or
    c == 0x0640

proc arabicBase*(c: int): int =
  ## A letter as Arabic matched either way has it: hamza's seats as the letter (أ إ آ ٱ ا, ؤ و,
  ## ئ ي), ى as ي, ة as ه; the rest as it is.
  case c
  of 0x0622, 0x0623, 0x0625, 0x0671, 0x0672, 0x0673: 0x0627
  of 0x0624: 0x0648
  of 0x0626, 0x0649, 0x06CC: 0x064A
  of 0x0629: 0x0647
  else: c

const latin1 = "AAAAAA?CEEEEIIIIDNOOOOO?OUUUUYT?aaaaaa?ceeeeiiiidnooooo?ouuuuyty"
  ## (U+00C0 .. U+00FF without their accents; Æ, ß, × and ÷ have cases of their own)

const latinA = "AaAaAaCcCcCcCcDdDdEeEeEeEeEeGgGgGgGgHhHhIiIiIiIiIi??JjKkkLlLlLlLlLlNnNnNnnNnOoOoOo??RrRrRrSsSsSsSsTtTtTtUuUuUuUuUuUuWwYyYZzZzZzs"
  ## (U+0100 .. U+017F, Latin Extended-A, without their accents; Ĳ, Œ and ı have cases of their own)

proc latinBase(c: int): string =
  ## (a Latin letter without its accent, lowered; "" when it is not one)
  case c
  of 0x00DF: "ss"
  of 0x00C6, 0x00E6: "ae"
  of 0x0152, 0x0153: "oe"
  of 0x0132, 0x0133: "ij"
  of 0x0130, 0x0131: "i"                      # (the Turkish dotted İ, dotless ı)
  of 0x00C0 .. 0x00C5, 0x00C7 .. 0x00D6, 0x00D8 .. 0x00DE, 0x00E0 .. 0x00E5, 0x00E7 .. 0x00F6,
     0x00F8 .. 0x00FF:
    $latin1[c - 0x00C0].toLowerAscii
  of 0x0100 .. 0x012F, 0x0134 .. 0x0151, 0x0154 .. 0x017F:
    $latinA[c - 0x0100].toLowerAscii
  of 0x0218, 0x0219: "s"                      # (Romanian ș, ț)
  of 0x021A, 0x021B: "t"
  else: ""

proc foldedText*(s: string): string =
  ## `s` lowered, its Latin letters without accents and its Arabic written either way (see the
  ## module): what `foldedHas` looks for and in.
  result = newStringOfCap(s.len)
  for r in s.runes:
    let c = int(r)
    if c < 0x80:
      result.add toLowerAscii(char(c))
    elif c in 0x0300 .. 0x036F: discard       # (an accent kept apart from its letter: macOS' names)
    elif arabicLeftOut(c): discard
    elif c == 0x00AD or c in 0x200B .. 0x200F or c in 0x202A .. 0x202E or c == 0x2060 or
         c in 0x2066 .. 0x2069 or c == 0xFEFF: discard   # (invisible: a soft hyphen, direction marks)
    else:
      let l = latinBase(c)
      if l.len > 0: result.add l
      elif c in 0x0600 .. 0x06FF: result.add $Rune(arabicBase(c))
      else: result.add $toLower(r)

proc foldedHas*(text, folded: string): bool =
  ## `folded` (made with `foldedText`) is in `text` as `foldedText` sees it. An empty `folded`
  ## is in every text.
  if folded.len == 0: return true
  var plain = true
  for ch in text:
    if ord(ch) >= 0x80:
      plain = false
      break
  if plain:
    # (ASCII: no string made -- a search through many names asks this of each)
    let n = text.len
    let m = folded.len
    if m > n: return false
    for i in 0 .. n - m:
      var k = 0
      while k < m and toLowerAscii(text[i + k]) == folded[k]: inc k
      if k == m: return true
    return false
  folded in foldedText(text)
