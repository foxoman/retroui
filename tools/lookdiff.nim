## (0.99.54) Every control in every look, light and dark, beside what the last release drew: a page with only
## what changed. The pictures of both are `tools/shots.nim`'s (SHOTS_AUDIT_ALL); `tools/lookdiff.sh` makes them
## of two trees and runs this.
##
##   nim c -r -d:release tools/lookdiff.nim OLD_FOLDER NEW_FOLDER OUT.html [old's name] [new's name]
##
## A picture is changed when a pixel of it is, by more than 4 in 255 (glass, blurred again from a page that moved, is off by 1 to 3). The page: the ones changed, most first --
## before, after, where --, the new, the gone. It stands alone (its pictures in it), and says nothing is wrong:
## what changed on purpose and what did not is for eyes. `lookdiff.txt` beside it has a line for each.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, algorithm, base64, sets, strformat]
import retroui/[gfx, imaging]

type Change = object
  name, look, scheme: string     ## `button`, `lumen`, `dark`
  file: string
  part: float                    ## how much of the picture changed (0..1; 1: another size)
  most: int                      ## the most a channel did

const TheirOwn = ["splashbox", "placesview"]
  ## (the kit's version, the disk's room: they change with every run -- at the end, not counted)
const MostShown = 300            ## (rows with their pictures; the rest are named)

proc named(file: string): (string, string, string) =
  ## `list-box-lumen-dark.png`: the control, the look, the scheme.
  var s = file[0 ..< ^4]
  var scheme = "light"
  if s.endsWith("-dark"):
    s.setLen s.len - 5
    scheme = "dark"
  let at = s.rfind('-')
  (s[0 ..< at], s[at + 1 .. ^1], scheme)

proc apart(a, b: uint32): int =
  for shift in [0, 8, 16]:
    result = max(result, abs(int((a shr shift) and 255) - int((b shr shift) and 255)))

proc compared(a, b: Bitmap): (float, int, Bitmap) =
  ## How much of `b` is not as in `a`, the most a channel moved, and `b` in gray with what changed in red.
  let shown = newBitmap(b.w, b.h)
  var n, most = 0
  for y in 0 ..< b.h:
    for x in 0 ..< b.w:
      let c = b.px[y * b.w + x]
      let d = if x < a.w and y < a.h: apart(a.px[y * a.w + x], c) else: 255
      most = max(most, d)
      if d > 4:
        inc n
        shown.px[y * b.w + x] = 0xFF_E0_20_20'u32
      else:
        let l = uint32((int((c shr 16) and 255) * 3 + int((c shr 8) and 255) * 6 + int(c and 255)) div 10)
        let g = 128'u32 + l div 2
        shown.px[y * b.w + x] = 0xFF000000'u32 or (g shl 16) or (g shl 8) or g
  let gone = max(0, a.w * a.h - b.w * b.h)      # (smaller than it was: that is a change too)
  (min(1.0, float(n + gone) / float(max(1, b.w * b.h))), most, shown)

proc inPage(png: string): string = "<img alt=\"\" src=\"data:image/png;base64," & encode(png) & "\">"

const Style = """<style>
:root{color-scheme:light dark;--b:#fff;--t:#1b1b1b;--q:#666;--l:#ddd}
@media(prefers-color-scheme:dark){:root{--b:#181818;--t:#eee;--q:#aaa;--l:#3a3a3a}}
body{font:15px/1.5 system-ui,sans-serif;margin:0 auto;max-width:1200px;padding:24px 16px;background:var(--b);color:var(--t)}
h1{font-size:22px;margin:0 0 4px}h2{font-size:17px;margin:28px 0 8px}p{color:var(--q);margin:0 0 12px}
section{border-top:1px solid var(--l);padding:14px 0}h3{font-size:15px;margin:0 0 8px}h3 small{color:var(--q);font-weight:400}
.r{display:flex;flex-wrap:wrap;gap:14px}figure{margin:0;max-width:100%}figcaption{color:var(--q);font-size:13px}
img{max-width:100%;height:auto;border:1px solid var(--l)}input{font:inherit;padding:6px 10px;width:280px;max-width:100%}
</style>"""

proc main() =
  if paramCount() < 3:
    quit "lookdiff: OLD_FOLDER NEW_FOLDER OUT.html [old's name] [new's name]"
  let (oldDir, newDir, outTo) = (paramStr(1), paramStr(2), paramStr(3))
  let oldName = if paramCount() > 3: paramStr(4) else: "before"
  let newName = if paramCount() > 4: paramStr(5) else: "this tree"
  var olds, news: HashSet[string]
  for k, f in walkDir(oldDir, relative = true):
    if k == pcFile and f.endsWith(".png"): olds.incl f
  for k, f in walkDir(newDir, relative = true):
    if k == pcFile and f.endsWith(".png"): news.incl f
  if news.len == 0 or olds.len == 0: quit "lookdiff: no pictures in " & (if news.len == 0: newDir else: oldDir)
  var changed: seq[Change]
  for f in news * olds:
    let a = readFile(oldDir / f)
    let b = readFile(newDir / f)
    if a == b: continue
    let (part, most, _) = compared(decodePng(a), decodePng(b))
    if part == 0: continue
    let (n, look, scheme) = named(f)
    changed.add Change(name: n, look: look, scheme: scheme, file: f, part: part, most: most)
  changed.sort proc (x, y: Change): int =
    result = cmp(x.name in TheirOwn, y.name in TheirOwn)
    if result == 0: result = cmp(y.part, x.part)
    if result == 0: result = cmp(x.file, y.file)
  var count = 0
  for c in changed:
    if c.name notin TheirOwn: inc count
  var added, gone: seq[string]
  for f in news - olds: added.add f
  for f in olds - news: gone.add f
  added.sort
  gone.sort
  var h = "<!DOCTYPE html><html lang=\"en\"><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width\">" &
          "<title>Looks: " & newName & " beside " & oldName & "</title>" & Style & "<body><h1>The looks: " & newName &
          " beside " & oldName & "</h1><p>" & $news.len & " pictures: " & $count & " changed, " & $added.len &
          " new, " & $gone.len & " gone.</p>"
  var told: string
  if changed.len > 0:
    h.add "<input id=\"f\" placeholder=\"A control or a look\" aria-label=\"Show only\"><h2>Changed</h2>"
  for i, c in changed:
    let line = &"{c.part * 100:.2f} %, at most {c.most} of 255"
    told.add &"changed\t{c.name}\t{c.look}\t{c.scheme}\t{c.part * 100:.2f}\t{c.most}\n"
    if i >= MostShown: continue
    let a = readFile(oldDir / c.file)
    let b = readFile(newDir / c.file)
    let (_, _, shown) = compared(decodePng(a), decodePng(b))
    h.add &"<section data-n=\"{c.name} {c.look} {c.scheme}\"><h3>{c.name} <small>{c.look}, {c.scheme}: {line}</small></h3>" &
          "<div class=\"r\"><figure>" & inPage(a) & "<figcaption>" & oldName & "</figcaption></figure><figure>" & inPage(b) &
          "<figcaption>" & newName & "</figcaption></figure><figure>" & inPage(encodePng(shown)) &
          "<figcaption>What changed</figcaption></figure></div></section>"
  if changed.len > MostShown:
    h.add "<p>" & $(changed.len - MostShown) & " more, not shown: lookdiff.txt has them all.</p>"
  for (what, list, dir) in [("New", added, newDir), ("Gone", gone, oldDir)]:
    if list.len == 0: continue
    h.add "<h2>" & what & "</h2>"
    for i, f in list:
      let (n, look, scheme) = named(f)
      told.add what.toLowerAscii & "\t" & n & "\t" & look & "\t" & scheme & "\n"
      if i < MostShown div 2:
        h.add &"<section data-n=\"{n} {look} {scheme}\"><h3>{n} <small>{look}, {scheme}</small></h3>" &
              inPage(readFile(dir / f)) & "</section>"
  h.add "<script>const f=document.getElementById('f');if(f)f.oninput=()=>{const w=f.value.toLowerCase().split(/\\s+/);" &
        "for(const s of document.querySelectorAll('section'))s.hidden=!w.every(x=>s.dataset.n.includes(x))}</script></body></html>\n"
  createDir(outTo.parentDir)
  writeFile(outTo, h)
  writeFile(outTo.changeFileExt("txt"), told)
  echo "lookdiff: ", news.len, " pictures of ", newName, " beside ", oldName, ": ", count, " changed, ",
       added.len, " new, ", gone.len, " gone"
  for i, c in changed:
    if c.name in TheirOwn: break
    if i == 20:
      echo "  ..."
      break
    echo &"  {c.name} ({c.look}, {c.scheme}): {c.part * 100:.2f} %"

main()
