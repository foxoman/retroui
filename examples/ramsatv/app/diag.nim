# Ramsa TV -- what the app did, written down for a report (2.5: the app is a test of the kit:
# Settings' "Copy Details for a Report" gives all of it). No address of a stream is kept: only
# what kind it is and how it ends.
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
# Ramsa TV is free software under the GNU General Public License, version 3 (LICENSE).

type
  PlayRec = object
    what: string                         # "live .m3u8", "film .mkv"
    test: bool                           # (opened by the self test)
    slot: int
    openedAt, firstAt, lastAt: int       # (ms of the app's clock; firstAt 0: never played)
    w, h: int
    format: string
    sounds, subs: int
    cueSeen, ended, wasBuffering: bool
    bufferings: int
    err: string
    pos, dur: int

var
  diagPlays: seq[PlayRec]
  diagUrl: array[2, string]
  diagEvents: seq[string]
  diagMem: seq[int]                      # the app's memory every 10 seconds (MB)
  diagMemAt = 0
  diagStart = epochTime()
  diagTesting = 0                        # the self test's step (0: not running)
  diagStepAt = 0
  diagResult = ""

proc diagEvent(what: string) =
  ## A line of what happened, with the app's clock (seconds since it opened).
  diagEvents.add formatFloat(epochTime() - diagStart, ffDecimal, 1) & "s  " & what
  if diagEvents.len > 80: diagEvents = diagEvents[^60 .. ^1]

proc diagWhere(): string =
  ## The page shown, as a short name ("home", "list", "info", "player").
  if plOpen: return "player"
  let p = nav.page.split(':')[0]
  ["home", "channels", "library", "settings"][clamp(tab, 0, 3)] & (if p.len > 0 and p != "home": "/" & p else: "")

proc diagFrame() =
  ## Called once a frame: the page said to the kit's frame report, the app's memory noted every
  ## ten seconds. (2.7: the frames' own count is the kit's -- `startFrameReport`, 0.99.7.)
  # (its name made when the page changed, written in place: not each frame -- 0.99.20)
  profPage = keptText(hash(plOpen) !& hash(nav.page) !& hash(tab), diagWhere())
  if ui.now >= diagMemAt:
    diagMemAt = ui.now + 10_000
    diagMem.add int(memoryNumbers().program div (1024 * 1024))
    if diagMem.len > 90: diagMem.delete(0)

proc diagKind(url: string; c: Chan): string =
  var ext = ""
  let path = url.split('?')[0]
  let dot = path.rfind('.')
  if dot > path.rfind('/') and path.len - dot <= 6: ext = path[dot .. ^1].toLowerAscii
  ["live", "film", "episode"][ord(c.kind)] & (if ext.len > 0: " " & ext else: " (no extension)") &
    (if url.startsWith("https"): " https" elif url.startsWith("http"): " http" elif url.startsWith("/"): " file" else: "")

proc diagPlay(slot: int; url: string; c: Chan; e: VideoEvent) =
  ## What the player of `slot` does with `url`, noted as it changes.
  if url.len == 0: return
  if diagUrl[slot] != url:
    diagUrl[slot] = url
    diagPlays.add PlayRec(what: diagKind(url, c), slot: slot, openedAt: ui.now, test: diagTesting > 0)
    if diagPlays.len > 12: diagPlays.delete(0)
    diagEvent("player " & $slot & " opens: " & diagPlays[^1].what)
  var at = -1
  for i in countdown(diagPlays.high, 0):
    if diagPlays[i].slot == slot:
      at = i
      break
  if at < 0: return
  template r: untyped = diagPlays[at]
  r.lastAt = ui.now
  if e.playing and r.firstAt == 0 and e.positionMs > 0:
    r.firstAt = ui.now
    diagEvent("player " & $slot & " plays after " & $(r.firstAt - r.openedAt) & " ms")
  let b = exo[slot].buffering
  if b and not r.wasBuffering and r.firstAt > 0:
    inc r.bufferings
    diagEvent("player " & $slot & " waits for more")
  r.wasBuffering = b
  if exo[slot].vw > 0 and r.w == 0: diagEvent("player " & $slot & " picture " & $exo[slot].vw & "x" & $exo[slot].vh)
  r.w = exo[slot].vw
  r.h = exo[slot].vh
  if exo[slot].format.len > 0: r.format = exo[slot].format
  if exo[slot].tracks.len > 0:
    r.sounds = 0
    r.subs = 0
    for t in exo[slot].tracks.split(';'):
      if t.startsWith("a|"): inc r.sounds
      elif t.startsWith("s|"): inc r.subs
  if exo[slot].cue.len > 0 and not r.cueSeen:
    r.cueSeen = true
    diagEvent("player " & $slot & " subtitles' words came")
  if e.error.len > 0 and e.error != r.err:
    r.err = e.error
    diagEvent("player " & $slot & " error: " & e.error)
  if e.ended and not r.ended:
    r.ended = true
    diagEvent("player " & $slot & " ended")
  r.pos = e.positionMs
  r.dur = e.durationMs

proc diagPlayLine(r: PlayRec): string =
  result = (if r.test: "[test] " else: "") & r.what & ": "
  if r.firstAt == 0:
    result.add "NEVER PLAYED (watched for " & $((r.lastAt - r.openedAt) div 1000) & " s)"
  else:
    result.add "played after " & $(r.firstAt - r.openedAt) & " ms, for " & $((r.lastAt - r.firstAt) div 1000) & " s"
  result.add "; picture " & (if r.w > 0: $r.w & "x" & $r.h else: "size not told")
  result.add "; sounds " & (if r.sounds == 0 and r.firstAt > 0: "0 -- NO SOUND PLAYABLE HERE" else: $r.sounds) & ", subtitles " & $r.subs & (if r.cueSeen: " (words shown)" else: "")
  result.add "; waited " & $r.bufferings & " times"
  result.add "; at " & $(r.pos div 1000) & " s of " & (if r.dur > 0: $(r.dur div 1000) & " s" else: "no length")
  if r.ended: result.add "; ended"
  if r.format.len > 0: result.add "; " & r.format
  if r.err.len > 0: result.add "; ERROR: " & r.err
