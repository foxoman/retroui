## (included by mediaplayer) macOS and iOS: AVFoundation's AVPlayer, the
## system's own player: it plays the sound itself, and an
## AVPlayerItemVideoOutput hands the kit each picture (BGRA), which the kit
## draws in the window -- under its menus and dialogs, as any drawing.
## Files and web addresses (MP4, MOV, HLS, MP3, AAC...), reached through
## the Objective-C runtime; AVFoundation and CoreVideo are loaded when the
## first video plays.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[dynlib, os, locks]
import native

proc objc_allocateClassPair(super: pointer; name: cstring; extra: int): pointer {.importc, cdecl.}
proc objc_registerClassPair(cls: pointer) {.importc, cdecl.}
proc class_addMethod(cls, name, imp: pointer; types: cstring): bool {.importc, cdecl.}
proc dispatch_queue_create(label: cstring; attr: pointer): pointer {.importc, cdecl.}

type
  CMTime {.bycopy.} = object
    value: int64
    timescale: int32
    flags: uint32
    epoch: int64
  MediaPlayer* = ref object
    ## A file or an address playing through AVFoundation.
    player, item, output: ObjcId
    frame*: Bitmap           ## the latest picture (nil: none yet)
    ended*: bool             ## it played to the end
    failed*: bool            ## it cannot be played
    video: bool
    volume: float
    started: bool            ## asked to play at least once
    lastPos: int
    rate: float32            ## (the speed: 1 as recorded)
    other: bool              ## (0.99.4: an AVPlayer of another's -- `wrapPlayer` --, not let go)
    legible: ObjcId          ## (0.99.4: the subtitles' words, `cueText`)

var
  avLib: LibHandle
  avState = 0                ## 0 not tried, 1 there, -1 not
  cvLock: proc (b: pointer; flags: uint64): int32 {.cdecl, gcsafe.}
  cvUnlock: proc (b: pointer; flags: uint64): int32 {.cdecl, gcsafe.}
  cvBase: proc (b: pointer): pointer {.cdecl, gcsafe.}
  cvRow: proc (b: pointer): csize_t {.cdecl, gcsafe.}
  cvWidth, cvHeight: proc (b: pointer): csize_t {.cdecl, gcsafe.}
  cvRelease: proc (b: pointer) {.cdecl, gcsafe.}
  cvFormatKey: ptr ObjcId        ## kCVPixelBufferPixelFormatTypeKey

const
  Frameworks = when defined(ios): "/System/Library/Frameworks/"
               else: "/System/Library/Frameworks/"
  Bgra = 0x42475241'u32          # kCVPixelFormatType_32BGRA ('BGRA')

proc playerAvailable*(): bool =
  ## AVFoundation is there (loaded the first time).
  if avState == 0:
    avState = -1
    let av = loadLib(Frameworks & "AVFoundation.framework/AVFoundation")
    avLib = av
    let cv = loadLib(Frameworks & "CoreVideo.framework/CoreVideo")
    if av != nil and cv != nil and objcClass("AVPlayer") != nil:
      cvLock = cast[typeof(cvLock)](cv.symAddr("CVPixelBufferLockBaseAddress"))
      cvUnlock = cast[typeof(cvUnlock)](cv.symAddr("CVPixelBufferUnlockBaseAddress"))
      cvBase = cast[typeof(cvBase)](cv.symAddr("CVPixelBufferGetBaseAddress"))
      cvRow = cast[typeof(cvRow)](cv.symAddr("CVPixelBufferGetBytesPerRow"))
      cvWidth = cast[typeof(cvWidth)](cv.symAddr("CVPixelBufferGetWidth"))
      cvHeight = cast[typeof(cvHeight)](cv.symAddr("CVPixelBufferGetHeight"))
      cvRelease = cast[typeof(cvRelease)](cv.symAddr("CVBufferRelease"))
      cvFormatKey = cast[ptr ObjcId](cv.symAddr("kCVPixelBufferPixelFormatTypeKey"))
      if cvLock != nil and cvUnlock != nil and cvBase != nil and cvRow != nil and
         cvWidth != nil and cvHeight != nil and cvRelease != nil and cvFormatKey != nil:
        avState = 1
  avState == 1

proc ms(t: CMTime): int =
  ## A CMTime in milliseconds (0 when it is not a time: indefinite, invalid).
  if (t.flags and 1) == 0 or (t.flags and (4 or 8 or 16)) != 0 or t.timescale <= 0: 0
  else: int(t.value * 1000 div int64(t.timescale))

proc dropCues(p: MediaPlayer)

proc close*(p: MediaPlayer) =
  ## Stops it and lets it go (one of another's, `wrapPlayer`: only the kit's hold of its pictures).
  if p == nil or p.player == nil: return
  autoreleasePool:
    p.dropCues()
    if not p.other: objcSend(void, p.player, "pause")
    if p.item != nil and p.output != nil: objcSend(void, p.item, "removeOutput:", p.output)
    if p.other and p.item != nil: objcSend(void, p.item, "release")
    if p.output != nil: objcSend(void, p.output, "release")
    objcSend(void, p.player, "release")
  p.player = nil
  p.item = nil
  p.output = nil

proc newOutput(): ObjcId =
  ## (an output of an item's pictures as BGRA, for the kit to draw)
  let fmt = objcSend(ObjcId, objcClass("NSNumber"), "numberWithUnsignedInt:", Bgra)
  let attrs = objcSend(ObjcId, objcClass("NSDictionary"), "dictionaryWithObject:forKey:", fmt, cvFormatKey[])
  objcSend(ObjcId, objcSend(ObjcId, objcClass("AVPlayerItemVideoOutput"), "alloc"),
           "initWithPixelBufferAttributes:", attrs)

# ---- the subtitles' words (0.99.4): an AVPlayerItemLegibleOutput's, told on a queue of its own ----

type CueSlot = object
  output: pointer                ## (the legible output it is of; nil: free)
  n: int
  text: array[1024, char]

var
  cueLock: Lock
  cueSlots: ptr array[8, CueSlot]

proc onCues(self, op, output, strings, natives: pointer; t: CMTime) {.cdecl.} =
  ## (legibleOutput:didOutputAttributedStrings:nativeSampleBuffers:forItemTime: -- the words now)
  var buf: array[1024, char]
  var n = 0
  let count = objcSend(int, strings, "count")
  for i in 0 ..< count:
    let s = objcSend(ObjcId, objcSend(ObjcId, strings, "objectAtIndex:", i), "string")
    let c = if s == nil: cstring(nil) else: objcSend(cstring, s, "UTF8String")
    if c == nil: continue
    if n > 0 and n < buf.high:
      buf[n] = '\n'
      inc n
    var k = 0
    while c[k] != '\0' and n < buf.high:
      buf[n] = c[k]
      inc n
      inc k
  withLock cueLock:
    for e in cueSlots[].mitems:
      if e.output == output:
        e.text = buf
        e.n = n

proc watchCues(p: MediaPlayer) =
  ## (the item's subtitles' words to `cueText`: a legible output of its own, its delegate the kit's)
  if p.item == nil or p.legible != nil or objcClass("AVPlayerItemLegibleOutput") == nil: return
  if cueSlots == nil:
    cueSlots = cast[ptr array[8, CueSlot]](allocShared0(sizeof(array[8, CueSlot])))
    initLock cueLock
  var cls = objcClass("RetroCueDelegate")
  if cls == nil:
    cls = objc_allocateClassPair(objcClass("NSObject"), "RetroCueDelegate", 0)
    discard class_addMethod(cls, sel("legibleOutput:didOutputAttributedStrings:nativeSampleBuffers:forItemTime:"),
                            cast[pointer](onCues), "v@:@@@{CMTime=qiIq}")
    objc_registerClassPair(cls)
  let o = objcSend(ObjcId, objcSend(ObjcId, objcClass("AVPlayerItemLegibleOutput"), "alloc"), "init")
  if o == nil: return
  var free = -1
  withLock cueLock:
    for i, e in cueSlots[]:
      if e.output == nil:
        cueSlots[i] = CueSlot(output: o)
        free = i
        break
  if free < 0:
    objcSend(void, o, "release")
    return
  let d = objcSend(ObjcId, objcSend(ObjcId, cls, "alloc"), "init")
  objcSend(void, o, "setDelegate:queue:", d, dispatch_queue_create("org.retro.cues", nil))
  objcSend(void, p.item, "addOutput:", o)
  p.legible = o

proc cueText*(p: MediaPlayer): string =
  ## (0.99.4) The subtitles' words shown now ("" none; lines apart by a new line) -- of the
  ## subtitles chosen (`chooseTrack`).
  if p == nil or p.legible == nil or cueSlots == nil: return
  withLock cueLock:
    for e in cueSlots[]:
      if e.output == p.legible:
        result = newString(e.n)
        for i in 0 ..< e.n: result[i] = e.text[i]

proc dropCues(p: MediaPlayer) =
  if p.legible == nil: return
  if p.item != nil: objcSend(void, p.item, "removeOutput:", p.legible)
  withLock cueLock:
    for e in cueSlots[].mitems:
      if e.output == p.legible: e = CueSlot()
  objcSend(void, p.legible, "release")
  p.legible = nil

# ---- the sound's and the subtitles' tracks (0.99.4) ----------------------------------------------

type AvTrack* = tuple[audio: bool; index: int; name, language: string; chosen: bool]
  ## A sound or subtitles the item has: `index` its place among those of its kind.

proc selectionGroup(p: MediaPlayer; audio: bool): ObjcId =
  ## (the item's group of sounds, or of subtitles; nil before it is ready)
  if p == nil or p.item == nil or avLib == nil or objcSend(int, p.item, "status") != 1: return nil
  let key = cast[ptr ObjcId](if audio: avLib.symAddr("AVMediaCharacteristicAudible")
                            else: avLib.symAddr("AVMediaCharacteristicLegible"))
  if key == nil: return nil
  objcSend(ObjcId, objcSend(ObjcId, p.item, "asset"), "mediaSelectionGroupForMediaCharacteristic:", key[])

proc mediaTracks*(p: MediaPlayer): seq[AvTrack] =
  ## (0.99.4) The sounds and the subtitles of what it plays (empty until it is ready), named by
  ## their language, the chosen ones said.
  autoreleasePool:
    for audio in [true, false]:
      let g = p.selectionGroup(audio)
      if g == nil: continue
      let opts = objcSend(ObjcId, g, "options")
      let sel = objcSend(ObjcId, objcSend(ObjcId, p.item, "currentMediaSelection"),
                         "selectedMediaOptionInMediaSelectionGroup:", g)
      for i in 0 ..< objcSend(int, opts, "count"):
        let o = objcSend(ObjcId, opts, "objectAtIndex:", i)
        result.add (audio, i, toNim(objcSend(ObjcId, o, "displayName")),
                    toNim(objcSend(ObjcId, o, "extendedLanguageTag")), o == sel)

proc chooseTrack*(p: MediaPlayer; audio: bool; index: int) =
  ## (0.99.4) The sound (`audio`) or the subtitles of `index` (`mediaTracks`) played; subtitles'
  ## -1: none.
  autoreleasePool:
    let g = p.selectionGroup(audio)
    if g == nil: return
    let opts = objcSend(ObjcId, g, "options")
    let o = if index >= 0 and index < objcSend(int, opts, "count"): objcSend(ObjcId, opts, "objectAtIndex:", index)
            else: ObjcId(nil)
    if o == nil and audio: return
    objcSend(void, p.item, "selectMediaOption:inMediaSelectionGroup:", o, g)

proc openWith(path: string; video: bool; audioSink: string; headers: openArray[(string, string)]): MediaPlayer =
  if not playerAvailable(): return nil
  let l = path.toLowerAscii
  let web = l.startsWith("http://") or l.startsWith("https://")
  if not web and not fileExists(path): return nil
  autoreleasePool:
    let url = if web: objcSend(ObjcId, objcClass("NSURL"), "URLWithString:", nsString(path))
              else: objcSend(ObjcId, objcClass("NSURL"), "fileURLWithPath:", nsString(path.absolutePath))
    if url == nil: return nil
    var player: ObjcId
    if headers.len > 0 and web:
      # (0.99.4: a stream's own headers -- User-Agent, Referer -- on each of its requests)
      let hs = objcSend(ObjcId, objcClass("NSMutableDictionary"), "dictionary")
      for (k, v) in headers: objcSend(void, hs, "setObject:forKey:", nsString(v), nsString(k))
      let opts = objcSend(ObjcId, objcClass("NSDictionary"), "dictionaryWithObject:forKey:", hs,
                          nsString("AVURLAssetHTTPHeaderFieldsKey"))
      let asset = objcSend(ObjcId, objcClass("AVURLAsset"), "URLAssetWithURL:options:", url, opts)
      if asset == nil: return nil
      let item = objcSend(ObjcId, objcClass("AVPlayerItem"), "playerItemWithAsset:", asset)
      player = objcSend(ObjcId, objcClass("AVPlayer"), "playerWithPlayerItem:", item)
    else:
      player = objcSend(ObjcId, objcClass("AVPlayer"), "playerWithURL:", url)
    if player == nil: return nil
    objcSend(void, player, "retain")
    result = MediaPlayer(player: player, video: video, volume: 1.0, rate: 1.0)
    result.item = objcSend(ObjcId, player, "currentItem")
    when defined(ios):
      if not video:
        # (a sound plays with the ring switch on silent, and on in the
        # background with UIBackgroundModes audio)
        let session = objcSend(ObjcId, objcClass("AVAudioSession"), "sharedInstance")
        if session != nil:
          discard objcSend(bool, session, "setCategory:error:",
                           nsString("AVAudioSessionCategoryPlayback"), ObjcId(nil))
          discard objcSend(bool, session, "setActive:error:", true, ObjcId(nil))
    if audioSink == "fakesink": objcSend(void, player, "setMuted:", true)
    if video and result.item != nil:
      # the pictures as BGRA, for the kit to draw
      let output = newOutput()
      if output != nil:
        objcSend(void, result.item, "addOutput:", output)
        result.output = output
      watchCues(result)

proc openPlayer*(path: string; video: bool; audioSink = ""): MediaPlayer =
  ## `path` (a file or a web address) ready to play, paused at its start;
  ## nil when AVFoundation is not there. `audioSink` "fakesink": no sound.
  openWith(path, video, audioSink, [])

proc openStream*(path: string; video: bool; headers: openArray[(string, string)]): MediaPlayer =
  ## (0.99.4) `openPlayer`, a web address asked with `headers` (User-Agent, Referer...).
  openWith(path, video, "", headers)

proc wrapPlayer*(player: pointer): MediaPlayer =
  ## (0.99.4) An AVPlayer of a package's or the app's own (`player`: its id), whose pictures the
  ## kit takes to draw (`poll`, `frame`) -- what it plays and how is its owner's; `close` lets go
  ## of the kit's hold only. nil when AVFoundation is not there.
  if player == nil or not playerAvailable(): return nil
  autoreleasePool:
    objcSend(void, ObjcId(player), "retain")
    result = MediaPlayer(player: ObjcId(player), video: true, volume: 1.0, rate: 1.0, other: true,
                         started: true)

proc play*(p: MediaPlayer) =
  ## Plays (on from where it is).
  if p == nil or p.player == nil: return
  p.ended = false
  p.started = true
  objcSend(void, p.player, "setMuted:", false)
  objcSend(void, p.player, "play")
  if p.rate != 1.0: objcSend(void, p.player, "setRate:", p.rate)

proc pause*(p: MediaPlayer) =
  ## Pauses where it is.
  if p != nil and p.player != nil: objcSend(void, p.player, "pause")

proc playing*(p: MediaPlayer): bool =
  ## It is playing.
  p != nil and p.player != nil and objcSend(float32, p.player, "rate") != 0

proc positionMs*(p: MediaPlayer): int =
  ## Where it is, in milliseconds.
  if p == nil or p.player == nil: 0 else: ms(objcSend(CMTime, p.player, "currentTime"))

proc durationMs*(p: MediaPlayer): int =
  ## How long it is, in milliseconds (0 when not known; a live stream).
  if p == nil or p.item == nil: 0 else: ms(objcSend(CMTime, p.item, "duration"))

proc setRate*(p: MediaPlayer; rate: float) =
  ## The speed it plays at (0.5 .. 3; 1 as recorded); a voice keeps its pitch.
  if p == nil or p.player == nil: return
  p.rate = float32(clamp(rate, 0.25, 4.0))
  if objcSend(float32, p.player, "rate") != 0: objcSend(void, p.player, "setRate:", p.rate)

proc seekMs*(p: MediaPlayer; ms: int) =
  ## Goes to `ms` milliseconds.
  if p == nil or p.player == nil: return
  p.ended = false
  let t = CMTime(value: int64(max(0, ms)), timescale: 1000, flags: 1, epoch: 0)
  objcSend(void, p.player, "seekToTime:", t)

proc setVolume*(p: MediaPlayer; v: float) =
  ## The volume (0..1 here; more is as 1).
  if p == nil or p.player == nil: return
  p.volume = clamp(v, 0.0, 4.0)
  objcSend(void, p.player, "setVolume:", float32(min(1.0, p.volume)))

proc showFirstPicture*(p: MediaPlayer) =
  ## Its first picture without playing (taken when the output has it).
  discard

proc takeFrame(p: MediaPlayer; t: CMTime): bool =
  let buf = objcSend(pointer, p.output, "copyPixelBufferForItemTime:itemTimeForDisplay:", t,
                     pointer(nil))
  if buf == nil: return false
  if cvLock(buf, 1) == 0:
    let w = int(cvWidth(buf))
    let h = int(cvHeight(buf))
    let row = int(cvRow(buf))
    let base = cast[ptr UncheckedArray[uint8]](cvBase(buf))
    if base != nil and w > 0 and h > 0 and w <= 8192 and h <= 8192 and row >= w * 4:
      if p.frame == nil or p.frame.w != w or p.frame.h != h: p.frame = newBitmap(w, h)
      for y in 0 ..< h:
        let src = cast[ptr UncheckedArray[uint32]](addr base[y * row])
        for x in 0 ..< w: p.frame.px[y * w + x] = src[x] or 0xFF000000'u32
      p.frame.changed()
      result = true
    discard cvUnlock(buf, 1)
  cvRelease(buf)

proc poll*(p: MediaPlayer): bool =
  ## Takes what happened: the end, an error, a new picture (then true).
  if p == nil or p.player == nil: return false
  autoreleasePool:
    if p.other:
      # (another's player: its item now -- a new one, the output moved to it)
      let now = objcSend(ObjcId, p.player, "currentItem")
      if now != p.item:
        # (the items held while the output is on them: the player may let go of one first)
        if p.item != nil:
          if p.output != nil: objcSend(void, p.item, "removeOutput:", p.output)
          objcSend(void, p.item, "release")
        p.item = now
        if now != nil: objcSend(void, now, "retain")
        if p.output == nil: p.output = newOutput()
        if now != nil and p.output != nil: objcSend(void, now, "addOutput:", p.output)
    if p.item != nil and objcSend(int, p.item, "status") == 2: p.failed = true   # failed
    let pos = p.positionMs
    let dur = p.durationMs
    if p.started and dur > 0 and pos >= dur - 40 and not p.playing and not p.ended:
      p.ended = true
    p.lastPos = pos
    if p.output != nil and p.item != nil:
      let t = objcSend(CMTime, p.item, "currentTime")
      if objcSend(bool, p.output, "hasNewPixelBufferForItemTime:", t) or p.frame == nil:
        result = p.takeFrame(t)
