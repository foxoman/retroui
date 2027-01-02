## retro_exoplayer: Media3's ExoPlayer in a Retro Nim UI app on Android -- video and sound from
## files and the web (HLS, DASH, MPEG-TS, MP4, WebM, MP3, AAC, FLAC...: what ExoPlayer plays),
## its picture where the app lays it out --, and the kit's own player (`videoView`) on every
## other system. A Retro package (docs/packages.md of Retro Nim UI): its Java, with ExoPlayer in
## it (android/classes.dex), goes in the APK of every app that imports it; nothing to set up.
##
## Two controls: `exoView`, a video with the kit's play / pause and position bar under it; and
## (0.2, retroui 0.99.4) `streamView`, a stream's picture alone in a place, for a TV or a film
## player that draws its own keys -- a stream's own headers (User-Agent, Referer), a short start
## and a broken stream tried again, the sound's and the subtitles' tracks and the subtitles'
## words, a player opened ahead and held (`streamPreload`), FFmpeg's sound decoders where the
## app brings them, its picture under the app's drawing, or drawn by the kit from the
## GPU (`texture`). (0.3, retroui 0.99.7) While nothing shows, what it waits for
## (`StreamEvent.waiting`: connecting, its header, a key frame) and a time out the app sets
## (`timeoutMs`); the sounds no decoder here plays (`unplayable`) and whether FFmpeg's decoders are
## in the APK (`ffmpeg`); the player's state posted to the app when it changes, not asked each frame.
##
## .. code-block:: nim
##   import retroui, retro_exoplayer
##   app "Watch", 640, 420:
##     let e = exoView("https://example.com/film.m3u8", autoplay = true)
##     if e.error.len > 0: label e.error
##
##   # a TV's player: the picture, its words, the keys of the app's own drawn on it
##   let s = streamView(url, rect(0, 0, ui.w, ui.h), key = "tv",
##                      headers = [("User-Agent", "RamsaTV/2"), ("Referer", "https://example.com/")])
##   for t in s.tracks:
##     if t.audio and t.language == "ar" and not t.chosen: streamChoose("tv", t)
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, tables, monotimes, times]
import retroui, retroui/[glue, media]
when defined(android): import std/os
when defined(android): import retroui/videotexture

when defined(exoplayerShared):
  # (0.3: ExoGlue alone -- the app brings Media3 itself, one copy of it in the APK: README)
  retroGlue(android = "android-shared")
else:
  retroGlue(android = "android")

const exoClass = "org.retro.exoplayer.ExoGlue"

type
  Exo = ref object
    url: string
    pos, dur: int
    playing, endedNow: bool
    error: string
    mode: string                 # (how it was opened: under, texture, hidden)
    buffering, live: bool
    w, h: int
    format, cue: string
    tracks: seq[StreamTrack]
    waiting: StreamWait
    waitedMs: int
    pausedBy: StreamPause
    unplayable: seq[string]
    ffmpeg: bool
    opened: MonoTime                # (elsewhere: when it was opened, for its time out)
    shown: bool                     # (elsewhere: it has played)
    shape: StreamShape              # (0.4: the shape sent, sent again when it changes)
    cueSent: CueStyle               # (0.4: the subtitles' look sent)
    bitrate, dropped: int           # (0.4: "stats")
    sound: string
    recorded: int64
  StreamTrack* = object
    ## A sound or subtitles of a stream (`StreamEvent.tracks`, `streamChoose`).
    audio*: bool                 ## a sound (else subtitles)
    group*, index*: int          ## (where the player has it)
    name*: string                ## its language's name ("Tamil"), else its label
    detail*: string              ## what kind: "Dolby Digital 5.1", "AAC Stereo", "Forced", "CC"
    language*: string            ## its language's tag ("ta"; "" not said)
    chosen*: bool                ## the one played
  StreamShape* = enum
    ## How the picture fills its place: whole (black round it), filling it (cut), stretched.
    ssFit, ssFill, ssStretch
  CueStyle* = object
    ## (0.4) How the subtitles' words look on the picture (`streamView(cueStyle)`).
    size*: float                 ## times the kit's text size (0 or 1: the same)
    ink*: Color                  ## the words' color
    plate*: Color                ## the plate under them (its alpha: how much shows through)
  StreamWait* = enum
    ## (0.3) What a stream that shows nothing yet waits for: nothing (it shows, or it stopped),
    ## an answer from its server or its file, its header (the first bytes in, its tracks not read
    ## yet), a key frame (its tracks read, no picture yet).
    swNone, swConnecting, swHeader, swKeyFrame
  StreamPause* = enum
    ## (0.8) Who paused a stream (`StreamEvent.pausedBy`): nobody -- it plays, or waits for more, or ended --; the user
    ## or the app (`streamPlay(key, false)`, the headset's key); another app's sound, a call (it goes on by itself
    ## when that was for a moment); its sound had nowhere to go: headphones pulled out.
    spNone, spUser, spFocus, spNoisy
  StreamEvent* = object
    ## What a `streamView` is doing.
    playing*, ended*: bool       ## playing; played to its end (this frame)
    buffering*: bool             ## waiting for more of it
    live*: bool                  ## a live stream (no length; `positionMs` from its start)
    positionMs*, durationMs*: int
    width*, height*: int         ## the picture's size, in its own shape (0: not known yet)
    format*: string              ## "1920x1080  avc1.640028  4.2 Mbps" (Android)
    tracks*: seq[StreamTrack]    ## its sounds and subtitles
    cue*: string                 ## the subtitles' words now ("" none; lines apart by a new line)
    error*: string               ## why it cannot play ("" when it can)
    waiting*: StreamWait         ## (0.3) while nothing shows: what for (`swNone` once it shows)
    waitedMs*: int               ## (0.3) how long it has waited so (0 once it shows)
    pausedBy*: StreamPause       ## (0.8) who paused it, as the system says it: nobody, the user, another app's sound, the
                                 ## headphones pulled out (Android; elsewhere only what the app itself paused)
    unplayable*: seq[string]     ## (0.3) its sounds no decoder here plays ("audio/ac3"; Android)
    ffmpeg*: bool                ## (0.3) FFmpeg's sound decoders are in the APK (Android)
    bitrate*: int                ## (0.4) bits a second it plays at: its picture's, else the
                                 ## network's measure (Android; 0 not known)
    droppedFrames*: int          ## (0.4) the frames the player could not show in time (Android)
    soundFormat*: string         ## (0.4) the sound played: "AAC Stereo 48 kHz" (Android)
    recordedBytes*: int64        ## (0.4) the bytes written by `streamRecord` so far (Android)

var players: Table[string, Exo]
var listening: bool

const DefaultCues* = CueStyle(size: 1.0, ink: color(255, 255, 255), plate: color(0, 0, 0, 150))
  ## (0.4) The subtitles' look as it was: the kit's size, white on a dark plate.

proc clock(ms: int): string =
  let s = max(0, ms) div 1000
  $(s div 60) & ":" & align($(s mod 60), 2, '0')

proc readState(e: Exo; st: string) =
  ## (the player's state as ExoGlue posts it when it changes: position, duration, playing, its
  ## state, buffering, live, ended, what it waits for, for how long, who paused it)
  let s = st.split('\t')
  if s.len < 7: return
  e.pos = (try: parseInt(s[0]) except ValueError: e.pos)
  e.dur = (try: parseInt(s[1]) except ValueError: e.dur)
  e.playing = s[2] == "1"
  e.buffering = s[4] == "1"
  e.live = s[5] == "1"
  e.waiting = if s.len < 9: swNone
              else: (case s[7]
                     of "connect": swConnecting
                     of "header": swHeader
                     of "key": swKeyFrame
                     else: swNone)
  e.waitedMs = if s.len < 9: 0 else: (try: parseInt(s[8]) except ValueError: 0)
  e.pausedBy = if s.len < 10 or s[9].len != 1 or s[9][0] notin '0' .. '3': spNone else: StreamPause(ord(s[9][0]) - ord('0'))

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
    of "ready":
      e.error = ""
      e.buffering = false
    of "buffering": e.buffering = true
    of "error":
      e.error = if p.len > 1 and p[1].len > 0: p[1] else: "It cannot be played."
      e.buffering = false
    of "size":
      let wh = (if p.len > 1: p[1] else: "").split('\t')
      if wh.len == 2:
        e.w = (try: parseInt(wh[0]) except ValueError: 0)
        e.h = (try: parseInt(wh[1]) except ValueError: 0)
    of "format": e.format = if p.len > 1: p[1] else: ""
    of "state": readState(e, if p.len > 1: p[1] else: "")
    of "sounds":
      let f = (if p.len > 1: p[1] else: "").split('\t')
      e.ffmpeg = f[0] == "1"
      e.unplayable = if f.len > 1 and f[1].len > 0: f[1].split(';') else: @[]
    of "cue": e.cue = (if p.len > 1: p[1] else: "").replace('\x01', '\n')
    of "stats":
      let f = (if p.len > 1: p[1] else: "").split('\t')
      if f.len >= 4:
        e.bitrate = (try: parseInt(f[0]) except ValueError: 0)
        e.dropped = (try: parseInt(f[1]) except ValueError: 0)
        e.sound = f[2]
        e.recorded = (try: parseBiggestInt(f[3]) except ValueError: 0)
    of "tracks":
      e.tracks.setLen 0
      for t in (if p.len > 1: p[1] else: "").split(';'):
        let f = t.split('|')
        if f.len >= 7:
          e.tracks.add StreamTrack(audio: f[0] == "a", group: (try: parseInt(f[1]) except ValueError: 0),
                                   index: (try: parseInt(f[2]) except ValueError: 0), name: f[3],
                                   chosen: f[4] == "1", detail: f[5], language: f[6])
    else: discard
    ui.redraw = true)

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
    # (0.99.7: its state posted when it changes -- `listen` --, not asked each frame)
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

# ---- a stream's picture alone (0.2) ----------------------------------------------------------------

proc headerLines(headers: openArray[(string, string)]): string =
  for (k, v) in headers:
    if result.len > 0: result.add '\n'
    result.add k & ": " & v.replace("\n", " ").replace("\t", " ")

proc pictureRect(r: Rect; w, h: int; shape: StreamShape): Rect =
  ## (the picture in its own shape in `r`: whole, filling it -- larger, cut --, or stretched)
  if w <= 0 or h <= 0 or shape == ssStretch: return r
  let wider = r.w * h > r.h * w
  if wider == (shape == ssFit):
    let pw = r.h * w div h
    rect(r.x + (r.w - pw) div 2, r.y, pw, r.h)
  else:
    let ph = r.w * h div w
    rect(r.x, r.y + (r.h - ph) div 2, r.w, ph)

proc drawCue*(r: Rect; cue: string; look = DefaultCues) =
  ## The subtitles' words `cue` at the foot of the picture in `r`, as `streamView` draws them --
  ## for the app's own picture (0.4: `look`, their size, color and plate).
  if cue.len == 0: return
  let st = TextStyle(size: float32(if look.size > 0: look.size else: 1.0))
  let lh = lineHeight(st)
  let lines = cue.splitLines
  var y = r.y + r.h - dp(16) - lines.len * (lh + dp(4))
  for l in lines:
    let tw = textWidth(l, st)
    let x = r.x + (r.w - tw) div 2
    fill(rect(x - dp(8), y - dp(2), tw + dp(16), lh + dp(4)), look.plate)
    text(x, y, l, look.ink, st)
    y += lh + dp(4)

proc streamView*(url: string; r: Rect; key = "stream"; headers: openArray[(string, string)] = [];
                 autoplay = true; audioLanguage = ""; textLanguage = ""; light = false;
                 texture = false; shape = ssFit; cues = true;
                 timeoutMs = 0; cueStyle = DefaultCues): StreamEvent {.discardable.} =
  ## A stream's (or a file's) picture alone in `r`, its sound with it -- the app draws its own keys
  ## on it or round it. `headers`: each request's (User-Agent, Referer, a token). `audioLanguage`,
  ## `textLanguage`: the sound's and the subtitles' languages asked for first ("ar"; "off": no
  ## subtitles). `light`: a second, small picture (half the buffer, 480 lines at most). `shape`:
  ## whole, filling its place or stretched. `cues`: the subtitles' words drawn on the picture
  ## (else only told: `StreamEvent.cue`). On Android ExoPlayer plays it -- HLS, DASH, MPEG-TS,
  ## a broken stream tried again three times, FFmpeg's sound decoders after the device's own where
  ## the APK has libffmpegJNI.so (README) --, its picture a view of its own under the app's
  ## (what the app draws after it is on it; 0.5: always), or with `texture`, while frames are
  ## drawn with the GPU, drawn by the kit as any picture of its own (`videoSurface`). Elsewhere it
  ## is the kit's `videoView` (AVFoundation on macOS and iOS: the headers, the tracks and the
  ## words too). `key` names it for `streamPlay`, `streamSeek`, `streamChoose`, `streamClose`...
  ## `timeoutMs` (0.3; 0 none): nothing shown that long after it was opened, the player stops and
  ## `error` says what it waited for -- `streamPlay` tries again; `waiting` says it meanwhile.
  ## The system's picture-in-picture: the kit's `setAutoPip`, `pictureInPicture`.
  ##
  ## 0.4: `cueStyle` the subtitles' look -- size, color, plate -- where they are drawn (the kit's,
  ## and the player's own view's on Android); `shape` changed while it plays (`streamShape`);
  ## `bitrate`, `droppedFrames`, `soundFormat` in what it says; `streamRecord` writes it to a file
  ## as it plays. Beside a picture narrower than its place (`ssFit`) is black -- the player's own
  ## view's box, or the kit's fill under a texture --: what the app draws there after
  ## `streamView` is on it.
  ##
  ## 0.6: on a foldable held as a laptop a stream that fills the window shows its picture above the
  ## fold, black under it (the kit's `aboveFold`): the app's keys at the foot of `r` are under the fold.
  when not defined(android):
    pushFrame(rect(r.x, r.y, r.w, 0))
    let v = videoView(url, height = r.h, w = r.w, autoplay = autoplay, controls = false, key = key,
                      headers = headers)
    discard popFrame()
    result.playing = v.playing
    result.ended = v.ended
    result.positionMs = v.positionMs
    result.durationMs = v.durationMs
    result.live = v.durationMs == 0 and v.playing and url.contains("://")
    result.error = v.error
    for t in videoTracks(key):
      result.tracks.add StreamTrack(audio: t.audio, index: t.index, name: t.name, language: t.language,
                                    chosen: t.chosen)
    result.cue = videoCue(key)
    if cues: drawCue(r, result.cue, cueStyle)
    # (what nothing showing waits for: here only that it does -- the kit's player tells no more)
    var e = players.getOrDefault(key)
    if e == nil or e.url != url:
      e = Exo(url: url, opened: getMonoTime())
      players[key] = e
    if v.playing or v.positionMs > 0: e.shown = true
    e.waiting = if e.shown or v.error.len > 0 or e.error.len > 0 or not autoplay: swNone else: swConnecting
    if e.waiting != swNone:
      e.waitedMs = int((getMonoTime() - e.opened).inMilliseconds)
      if timeoutMs > 0 and e.waitedMs > timeoutMs:
        e.waiting = swNone
        e.error = "Nothing to show after " & $(timeoutMs div 1000) & " s"
        playVideo(key, false)
      wakeIn(250)
    else: e.waitedMs = 0
    result.waiting = e.waiting
    result.waitedMs = e.waitedMs
    if v.playing: e.pausedBy = spNone
    result.pausedBy = e.pausedBy
    if result.error.len == 0: result.error = e.error
    discard (audioLanguage, textLanguage, light, texture, shape)
  else:
    listen()
    var e = players.getOrDefault(key)
    if e == nil:
      e = Exo()
      players[key] = e
    let rest = belowFold(r)
    if rest.h > 0: fill(rect(r.x, rest.y, r.w, rest.h), color(0, 0, 0))
    let r = aboveFold(r)
    let pr = pictureRect(r, e.w, e.h, shape)
    var tex = texture
    if tex:
      # (the kit's texture, the player's pictures drawn into it -- not while frames are drawn on
      # the CPU: its own view then)
      fill(r, color(0, 0, 0))
      if shape == ssFill: pushClip(r)
      tex = videoSurface(key, pr)
      if shape == ssFill: popClip()
    let mode = if tex: "ut" else: "u"
    if e.url != url or e.mode != mode:
      if e.url.len > 0 and e.mode != mode and "t" notin mode: closeVideoTexture(key)
      e.url = url
      e.mode = mode
      e.error = ""
      e.playing = autoplay
      e.waiting = swConnecting
      e.waitedMs = 0
      e.unplayable.setLen 0
      discard glueCall(exoClass, "open", key, (if url.startsWith("/"): "file://" & url else: url),
                       if autoplay: "1" else: "0", headerLines(headers), if light: "1" else: "0",
                       audioLanguage, textLanguage, "1", if tex: "1" else: "0", "0",
                       if cues: "1" else: "0", $max(0, timeoutMs))
      if shape != ssFit: discard glueCall(exoClass, "shape", key, $ord(shape))
      e.shape = shape
      e.cueSent = DefaultCues
    if shape != e.shape:
      # (0.4: changed while it plays -- a tap to fill the screen --, sent then)
      e.shape = shape
      discard glueCall(exoClass, "shape", key, $ord(shape))
    if cueStyle != e.cueSent:
      e.cueSent = cueStyle
      proc argb(c: Color): string = $(uint32(if c.a == 0: 255'u8 else: c.a) shl 24 or uint32(c.r) shl 16 or
                                      uint32(c.g) shl 8 or uint32(c.b))
      discard glueCall(exoClass, "cuestyle", key,
                       $(float(dp(18)) * float(pxScale) * (if cueStyle.size > 0: cueStyle.size else: 1.0)),
                       argb(cueStyle.ink), argb(cueStyle.plate))
    if not tex: glueView(key, r)
    # (0.3: the state posted by the player when it changes -- `listen` --: nothing asked each frame;
    # a glue call a frame cost a page with a finger down a third of its frames)
    if cues: drawCue(pr, e.cue, cueStyle)
    if e.playing or e.buffering or e.waiting != swNone: wakeIn(250)
    result = StreamEvent(playing: e.playing, ended: e.endedNow, buffering: e.buffering, live: e.live,
                         positionMs: e.pos, durationMs: e.dur, width: e.w, height: e.h, format: e.format,
                         tracks: e.tracks, cue: e.cue, error: e.error, waiting: e.waiting,
                         waitedMs: e.waitedMs, pausedBy: e.pausedBy, unplayable: e.unplayable, ffmpeg: e.ffmpeg,
                         bitrate: e.bitrate, droppedFrames: e.dropped, soundFormat: e.sound,
                         recordedBytes: e.recorded)
    e.endedNow = false

proc streamView*(url: string; r: Rect; key = "stream"; headers: openArray[(string, string)] = []; autoplay = true;
                 audioLanguage = ""; textLanguage = ""; light = false; under: bool; texture = false; shape = ssFit;
                 cues = true; timeoutMs = 0; cueStyle = DefaultCues): StreamEvent
    {.discardable, deprecated: "a stream is always under what the app draws after it: leave `under` out (gone in 1.0)".} =
  ## `streamView` as it was before 0.5: its `under` changes nothing.
  streamView(url, r, key, headers, autoplay, audioLanguage, textLanguage, light, texture, shape, cues, timeoutMs, cueStyle)

proc streamPreload*(url: string; key: string; headers: openArray[(string, string)] = [];
                    light = false; audioLanguage = ""; textLanguage = "") =
  ## `url` opened ahead and held, paused and unseen, so the `streamView` of `key` with it starts at
  ## once -- the next episode while this one ends, the channel after this one.
  when defined(android):
    listen()
    var e = players.getOrDefault(key)
    if e == nil:
      e = Exo()
      players[key] = e
    if e.url == url: return
    e.url = url
    e.mode = "h"
    discard glueCall(exoClass, "open", key, (if url.startsWith("/"): "file://" & url else: url), "0",
                     headerLines(headers), if light: "1" else: "0", audioLanguage, textLanguage, "0", "0", "1")
  else:
    preloadVideo(url, key, headers)
    discard (light, audioLanguage, textLanguage)

proc streamPlay*(key: string; play = true) =
  ## Plays (or with `play` false pauses) the `streamView` of `key` -- after its time out, tried again.
  let e = players.getOrDefault(key)
  if e != nil: e.pausedBy = if play: spNone else: spUser
  if e != nil and play:
    when defined(android):
      e.error = ""
    else:
      if e.error.len > 0:
        e.error = ""
        e.opened = getMonoTime()
        e.waitedMs = 0
  exoPlay(key, play)

proc streamSeek*(key: string; ms: int) =
  ## The `streamView` of `key` sent to `ms` milliseconds.
  exoSeek(key, ms)

proc streamSpeed*(key: string; speed: float) =
  ## How fast the `streamView` of `key` plays (0.5 .. 3; a voice keeps its pitch). Android.
  exoSpeed(key, speed)

proc streamVolume*(key: string; volume: float) =
  ## The `streamView` of `key`'s volume (0 .. 1).
  when defined(android): discard glueCall(exoClass, "volume", key, $clamp(volume, 0.0, 1.0))
  else: setPlayerVolume(key, volume)

proc streamChoose*(key: string; t: StreamTrack) =
  ## The sound or the subtitles `t` (`StreamEvent.tracks`) played by the `streamView` of `key`.
  when defined(android): discard glueCall(exoClass, "choose", key, $t.group, $t.index)
  else: chooseVideoTrack(key, VideoTrack(audio: t.audio, index: t.index))

proc streamTextOff*(key: string) =
  ## No subtitles for the `streamView` of `key`.
  when defined(android): discard glueCall(exoClass, "textoff", key)
  else: setVideoText(key, false)

proc streamShape*(key: string; shape: StreamShape) =
  ## (0.4) The picture of the `streamView` of `key` whole, filling its place or stretched -- now,
  ## while it plays (as its `shape` changed).
  when defined(android):
    let e = players.getOrDefault(key)
    if e != nil: e.shape = shape
    discard glueCall(exoClass, "shape", key, $ord(shape))
  else: discard (key, shape)

proc streamRecord*(key, path: string): bool {.discardable.} =
  ## (0.4) What the `streamView` of `key` plays written to the file `path` as it comes, while it
  ## plays on -- an MPEG-TS stream, or HLS of TS pieces, plays back as it was (HLS whose sound and
  ## picture come apart is not kept whole) --, until `streamRecordStop` or the player closes;
  ## `StreamEvent.recordedBytes` says how much. False where it cannot (Android only). A recording
  ## that goes on with no player -- a timer's, one kept after its channel is left or its view
  ## closed --: the kit's `recordStream(url, path, seconds, headers)` (retroui 0.99.16, every
  ## system), from the stream's address.
  when defined(android): glueCall(exoClass, "record", key, path) == "1"
  else:
    discard (key, path)
    false

proc streamRecordStop*(key: string) =
  ## (0.4) The recording of `streamRecord` ended, its file whole.
  when defined(android): discard glueCall(exoClass, "stoprecord", key)
  else: discard key

proc streamClose*(key: string) =
  ## Lets the player of the `streamView` (or `streamPreload`) of `key` go.
  when defined(android):
    let e = players.getOrDefault(key)
    exoClose(key)
    if e != nil and "t" in e.mode: closeVideoTexture(key)
  else:
    players.del key
    closeVideo(key)
