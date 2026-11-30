## A book as a web page whose pages turn (0.90): its pages as pictures and one page of HTML that
## shows them two by two, turning each as a paper page turns -- the arrows, a click on a page's
## edge, a swipe, the keyboard --, one page at a time on a phone held upright. Arabic books turn
## the other way (`rtl`). Nothing from the network: the folder works opened from a disk too.
##
## .. code-block:: nim
##   let index = writeFlipbook(book, "/home/me/Brochure", rtl = false)
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils]
import gfx, imaging, jpeg, photobook

proc htmlEscape(s: string): string =
  for c in s:
    case c
    of '&': result.add "&amp;"
    of '<': result.add "&lt;"
    of '>': result.add "&gt;"
    of '"': result.add "&quot;"
    else: result.add c

proc flipbookHtml*(title: string; pages, w, h: int; rtl = false; ext = ".jpg"): string =
  ## The page that shows a flipbook of `pages` pictures (pages/001.jpg...), each `w` x `h`.
  let ratio = formatFloat(w / max(1, h), ffDecimal, 5)
  result = """<!doctype html>
<html lang="""" & (if rtl: "ar" else: "en") & """" dir="ltr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>""" & htmlEscape(title) & """</title>
<style>
:root { --bg: #e9e6df; --fg: #2b2b2b; --shade: rgba(0,0,0,.18); }
@media (prefers-color-scheme: dark) { :root { --bg: #1d1d1f; --fg: #e8e8e8; --shade: rgba(0,0,0,.5); } }
* { box-sizing: border-box; }
html, body { margin: 0; height: 100%; background: var(--bg); color: var(--fg);
  font: 15px system-ui, sans-serif; overflow: hidden; touch-action: pan-y; }
#stage { position: absolute; inset: 0 0 56px 0; display: flex; align-items: center; justify-content: center;
  perspective: 2400px; }
#book { position: relative; }
.page { position: absolute; top: 0; height: 100%; background: #fff center / cover no-repeat;
  box-shadow: 0 6px 22px var(--shade); }
.page.l { left: 0; } .page.r { right: 0; }
#leaf { position: absolute; top: 0; height: 100%; transform-style: preserve-3d; display: none; }
#leaf .face { position: absolute; inset: 0; background: #fff center / cover no-repeat; backface-visibility: hidden; }
#leaf .back { transform: rotateY(180deg); }
#leaf.anim { transition: transform .7s cubic-bezier(.3,.1,.25,1); }
nav { position: absolute; left: 0; right: 0; bottom: 0; height: 56px; display: flex; gap: 14px;
  align-items: center; justify-content: center; }
nav button { width: 44px; height: 40px; border-radius: 10px; border: 1px solid var(--shade);
  background: transparent; color: var(--fg); font-size: 22px; cursor: pointer; }
nav button:disabled { opacity: .35; cursor: default; }
#at { min-width: 90px; text-align: center; font-variant-numeric: tabular-nums; }
</style>
</head>
<body>
<div id="stage"><div id="book"><div id="pl" class="page l"></div><div id="pr" class="page r"></div>
<div id="leaf"><div class="face front"></div><div class="face back"></div></div></div></div>
<nav><button id="prev" aria-label="Previous">&#8249;</button><span id="at"></span>
<button id="next" aria-label="Next">&#8250;</button></nav>
<script>
(() => {
const N = """ & $pages & """, RATIO = """ & ratio & """, RTL = """ & (if rtl: "true" else: "false") &
    """, EXT = """" & ext & """";
const src = i => 'pages/' + String(i + 1).padStart(3, '0') + EXT;
const $ = id => document.getElementById(id);
const book = $('book'), pl = $('pl'), pr = $('pr'), leaf = $('leaf');
const front = leaf.querySelector('.front'), back = leaf.querySelector('.back');
let single = false, at = 0, busy = false;   // at: the first page shown (spreads: 0, then 1, 3, 5...)
// (the pictures loaded ahead, so that a page turned shows at once)
const cache = [];
function warm(i) { for (let k = i - 2; k <= i + 4; k++) if (k >= 0 && k < N && !cache[k]) { cache[k] = new Image(); cache[k].src = src(k); } }
function bg(el, i) { el.style.backgroundImage = (i >= 0 && i < N) ? 'url("' + src(i) + '")' : 'none';
  el.style.visibility = (i >= 0 && i < N) ? 'visible' : 'hidden'; }
// (the pages seen: on a spread the first alone on its side, then two by two)
function shown(a) {
  if (single) return [a, -1];
  if (a === 0) return RTL ? [0, -1] : [-1, 0];
  const p = [a, a + 1];
  return RTL ? [p[1], p[0]] : p;
}
function layout() {
  const sw = innerWidth - 24, sh = innerHeight - 56 - 24;
  single = sw / sh < RATIO * 1.25;
  const pw = Math.min(single ? sw : sw / 2, sh * RATIO), ph = pw / RATIO;
  book.style.width = (single ? pw : pw * 2) + 'px'; book.style.height = ph + 'px';
  for (const el of [pl, pr, leaf]) el.style.width = pw + 'px';
  if (single) { pr.style.display = 'none'; pl.style.left = '0'; }
  else { pr.style.display = ''; }
  if (!single && at > 0 && at % 2 === 0) at -= 1;
  draw();
}
function draw() {
  const [a, b] = shown(at);
  bg(pl, a); bg(pr, b);
  const last = single ? at : (at === 0 ? 0 : at + 1);
  $('at').textContent = single ? (at + 1) + ' / ' + N
                               : (at === 0 ? '1' : (at + 1) + (at + 2 <= N ? '–' + (at + 2) : '')) + ' / ' + N;
  $('prev').disabled = at <= 0; $('next').disabled = last >= N - 1;
  warm(at);
}
function step(dir) {   // dir: +1 on through the book, -1 back
  if (busy) return;
  const to = single ? at + dir : (at === 0 ? (dir > 0 ? 1 : 0) : at + 2 * dir);
  const nt = Math.max(0, single ? to : (to < 1 ? 0 : to));
  if (nt === at || nt >= N || (dir < 0 && at === 0)) return;
  if (single) { at = nt; draw(); return; }
  // (the leaf: the page on the side it turns from, its other face the page that comes; turned round the spine)
  const forward = (dir > 0) !== RTL;          // the leaf goes from right to left
  const [na, nb] = shown(nt), [ca, cb] = shown(at);
  busy = true;
  leaf.className = ''; leaf.style.display = 'block';
  const pw = parseFloat(pl.style.width);
  if (forward) {
    leaf.style.left = pw + 'px'; leaf.style.transformOrigin = 'left center'; leaf.style.transform = 'rotateY(0deg)';
    bg(front, cb); bg(back, na); bg(pr, nb);
  } else {
    leaf.style.left = '0'; leaf.style.transformOrigin = 'right center'; leaf.style.transform = 'rotateY(0deg)';
    bg(front, ca); bg(back, nb); bg(pl, na);
  }
  requestAnimationFrame(() => requestAnimationFrame(() => {
    leaf.className = 'anim';
    leaf.style.transform = forward ? 'rotateY(-180deg)' : 'rotateY(180deg)';
  }));
  setTimeout(() => { at = nt; leaf.style.display = 'none'; leaf.className = ''; busy = false; draw(); }, 720);
}
const next = () => step(1), prev = () => step(-1);
$('next').onclick = next; $('prev').onclick = prev;
addEventListener('keydown', e => {
  if (e.key === 'ArrowRight') RTL ? prev() : next();
  else if (e.key === 'ArrowLeft') RTL ? next() : prev();
  else if (e.key === 'PageDown' || e.key === ' ') next();
  else if (e.key === 'PageUp') prev();
  else if (e.key === 'Home') { at = 0; draw(); }
  else if (e.key === 'End') { at = single ? N - 1 : Math.max(0, N - 1 - ((N - 1) % 2 === 0 ? 1 : 0)); if (!single && at % 2 === 0 && at > 0) at -= 1; draw(); }
});
book.addEventListener('click', e => {
  const r = book.getBoundingClientRect(), x = (e.clientX - r.left) / r.width;
  if (x > 0.5) RTL ? prev() : next(); else RTL ? next() : prev();
});
let sx = null;
book.addEventListener('touchstart', e => { sx = e.touches[0].clientX; }, { passive: true });
book.addEventListener('touchend', e => {
  if (sx === null) return;
  const dx = e.changedTouches[0].clientX - sx; sx = null;
  if (Math.abs(dx) < 40) return;
  if (dx < 0) RTL ? prev() : next(); else RTL ? next() : prev();
});
addEventListener('resize', layout);
layout();
})();
</script>
</body>
</html>
"""

proc writeFlipbookPage*(b: Book; dir: string; i: int; quality = 85; maxSide = 1600): (int, int) =
  ## Page `i` of book `b` written into flipbook folder `dir` (`dir`/pages/NNN.jpg, at most `maxSide`
  ## pixels on its longer side); its size. A page at a time, the window answers in between: then
  ## `finishFlipbook` (`writeFlipbook` does all).
  createDir(dir / "pages")
  var pic = b.pagePicture(i)
  if max(pic.w, pic.h) > maxSide: pic = thumbnail(pic, maxSide, maxSide)
  writeFile(dir / "pages" / (align($(i + 1), 3, '0') & ".jpg"), encodeJpeg(pic, quality))
  (pic.w, pic.h)

proc finishFlipbook*(b: Book; dir: string; w, h: int; rtl = false): string =
  ## The page of flipbook folder `dir` that shows book `b`'s pages written there, `w` x `h` (the
  ## first page's size, `writeFlipbookPage`): `dir`/index.html, its path.
  result = dir / "index.html"
  writeFile(result, flipbookHtml(b.name, b.pages.len, max(1, w), max(1, h), rtl))

proc writeFlipbook*(b: Book; dir: string; rtl = false; quality = 85; maxSide = 1600;
                    progress: proc (done, total: int) = nil): string =
  ## Book `b` as a flipbook in folder `dir` (made when it is not there): its pages as JPEG
  ## pictures in `dir`/pages, at most `maxSide` pixels on their longer side, and `dir`/index.html
  ## that shows them; its path. `rtl`: an Arabic book, its pages turning from left to right.
  createDir(dir / "pages")
  var w, h = 0
  for i in 0 ..< b.pages.len:
    let (pw, ph) = writeFlipbookPage(b, dir, i, quality, maxSide)
    if i == 0: (w, h) = (pw, ph)
    if progress != nil: progress(i + 1, b.pages.len)
  finishFlipbook(b, dir, w, h, rtl)
