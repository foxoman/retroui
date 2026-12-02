## retro_exoplayer: Media3's ExoPlayer in a Retro Nim UI app on Android -- video and sound from
## files and the web (HLS, DASH, MP4, WebM, MP3, AAC, FLAC...: what ExoPlayer plays), its
## picture where the app lays it out, the kit's controls under it --, and the kit's own player
## (`videoView`) on every other system. A Retro package (docs/packages.md of Retro Nim UI): its
## Java, with ExoPlayer in it (android/classes.dex), goes in the APK of every app that imports
## it; nothing to set up.
##
## .. code-block:: nim
##   import retroui, retro_exoplayer
##   app "Watch", 640, 420:
##     let e = exoView("https://example.com/film.m3u8", autoplay = true)
##     if e.error.len > 0: label e.error
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, tables]
import retroui, retroui/[glue, media]
when defined(android): import std/os

retroGlue(android = "android")

const exoClass = "org.retro.exoplayer.ExoGlue"

type Exo = ref object
  url: string
  pos, dur: int
  playing, endedNow: bool
  error: string

var players: Table[string, Exo]
var listening: bool

proc clock(ms: int): string =
  let s = max(0, ms) div 1000
  $(s div 60) & ":" & align($(s mod 60), 2, '0')

proc listen() =
  ## (what ExoPlayer says, on the channel "exo": "event", "key\tdata")
  if listening: return
  listening = true
  onGlue("exo", proc (event, data: string) =
    let p = data.split('\t', 1)
    let e = players.getOrDefault(p[0])
    if e == nil: return
    case event
    of "ended":
      e.endedNow = true
      e.playing = false
    of "playing": e.playing = true
    of "paused": e.playing = false
    of "ready": e.error = ""
    of "error": e.error = if p.len > 1 and p[1].len > 0: p[1] else: "It cannot be played."
    else: discard)

proc exoView*(url: string; height = -1; w = 0; autoplay = false; controls = true;
              key = ""): VideoEvent {.discardable.} =
  ## A video (or a sound) in the window, played by ExoPlayer on Android: play / pause, a position
  ## bar and the time under it (`controls`); a click on the picture plays and pauses, Space too
  ## when it has the focus. `url`: a web address or a file (`file:///...`, a content:// one).
  ## `key` tells several apart. Elsewhere it is the kit's `videoView`. What it is doing comes
  ## back as `videoView`'s does.
  when not defined(android):
    result = videoView(url, height, w, autoplay, controls, key)
  else:
    listen()
    let k = if key.len > 0: key else: url
    var e = players.getOrDefault(k)
    if e == nil:
      e = Exo()
      players[k] = e
    if e.url != url:
      e.url = url
      e.error = ""
      e.playing = autoplay
      discard glueCall(exoClass, "open", k, (if url.startsWith("/"): "file://" & url else: url),
                       if autoplay: "1" else: "0")
    let s = glueCall(exoClass, "state", k).split('\t')
    if s.len >= 3:
      try:
        e.pos = parseInt(s[0])
        e.dur = parseInt(s[1])
        e.playing = s[2] == "1"
      except ValueError: discard
    let barH = if controls: CtrlH + dp(6) else: 0
    let th = ui.theme
    let hh = if height < 0: remainingH() else: height
    let r = place(if w > 0: w else: 0, hh, fill = w <= 0)
    let area = rect(r.x, r.y, r.w, max(dp(20), r.h - barH))
    let id = idOf("exo:" & k)
    let hit = interact(id, area)
    var toggle = hit.clicked
    if hit.focused and canInput() and keyHit(KeySpace): toggle = true
    fill(area, color(0, 0, 0))
    glueView(k, area)
    if hit.focused: focusDots(inset(area, 2))
    if controls:
      let bar = rect(r.x, area.y + area.h, r.w, barH)
      beginKeepSides(bar)              # (play points right, time runs right: in every language)
      fill(bar, th.face)
      let b = rect(bar.x + dp(3), bar.y + dp(3), CtrlH, CtrlH)
      let bh = interact(id + 1, b, focusable = false)
      buttonFace(b, bh.down, rounded = false, bevel = 1, hot = hovered(b))
      if e.playing:
        let bw = max(2, CtrlH div 7)
        fill(b.x + b.w div 2 - bw - bw div 2, b.y + CtrlH div 4, bw, CtrlH div 2, th.text)
        fill(b.x + b.w div 2 + bw div 2, b.y + CtrlH div 4, bw, CtrlH div 2, th.text)
      else: arrow(b.x + b.w div 2 + 1, b.y + b.h div 2, dRight, th.text, CtrlH div 2)
      if bh.clicked: toggle = true
      let tt = clock(e.pos) & " / " & clock(e.dur)
      let tw = textWidth(tt)
      let track = rect(b.x + b.w + dp(8), bar.y + barH div 2 - dp(4),
                       max(dp(20), bar.x + bar.w - tw - dp(12) - (b.x + b.w + dp(8))), dp(8))
      let th2 = interact(id + 2, rect(track.x, bar.y, track.w, barH), focusable = false)
      if th2.down and e.dur > 0:
        let ms = clamp((ui.mx - track.x) * e.dur div max(1, track.w), 0, e.dur)
        if abs(ms - e.pos) > 250:
          discard glueCall(exoClass, "seek", k, $ms)
          e.pos = ms
      fill(track, th.field)
      sunken(track)
      if e.dur > 0:
        let fx = track.w * clamp(e.pos, 0, e.dur) div e.dur
        fill(rect(track.x + 1, track.y + 1, max(0, fx - 1), track.h - 2), th.select)
        buttonFace(rect(track.x + fx - dp(4), bar.y + dp(4), dp(8), barH - dp(8)), false,
                   rounded = false, bevel = 1)
      text(bar.x + bar.w - tw - dp(6), bar.y + (barH - FontH) div 2, tt, th.text)
      endKeepSides()
    if toggle:
      discard glueCall(exoClass, if e.playing: "pause" else: "play", k)
      e.playing = not e.playing
    if e.playing: wakeIn(250)
    result.playing = e.playing
    result.ended = e.endedNow
    e.endedNow = false
    result.positionMs = e.pos
    result.durationMs = e.dur
    result.error = e.error
    if accessOn: accessNode(arImage, url.extractFilename, id = id, r = r, help = "video")
    ui.lastId = id
    ui.lastRect = r

proc exoPlay*(key: string; play = true) =
  ## Plays (or with `play` false pauses) the `exoView` of `key` (or its url).
  when defined(android): discard glueCall(exoClass, if play: "play" else: "pause", key)
  else: playVideo(key, play)

proc exoSeek*(key: string; ms: int) =
  ## The `exoView` of `key` sent to `ms` milliseconds.
  when defined(android): discard glueCall(exoClass, "seek", key, $max(0, ms))
  else: seekVideo(key, ms)

proc exoSpeed*(key: string; speed: float) =
  ## How fast the `exoView` of `key` plays (0.5 .. 3; a voice keeps its pitch). Android.
  when defined(android): discard glueCall(exoClass, "speed", key, $speed)
  else: discard (key, speed)

proc exoClose*(key: string) =
  ## Lets the player of the `exoView` of `key` go.
  when defined(android):
    players.del key
    closeGlueView(key)
    discard glueCall(exoClass, "close", key)
  else: closeVideo(key)
