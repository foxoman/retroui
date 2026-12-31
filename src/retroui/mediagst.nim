## GStreamer, when the system has it (most Linux desktops do), loaded at
## run time: `retroui/media` plays sound files of any kind (MP3, OGG, AAC,
## FLAC...) and shows video in the window with it, from files and web
## addresses. Without GStreamer,
## `gstAvailable` is false and nothing else here is used. Apps use it
## through `retroui/media`'s `videoView` and `playSound`.
##
## ```nim
## if gstAvailable():
##   let p = gstOpen("song.ogg", video = false)
##   if p != nil:
##     p.play()
##     echo p.durationMs()
## ```

import std/[os, strutils]
import uirelays/target   # (androidApp: an APK, not a program in Termux)
import uirelays/there
when not (androidApp or defined(ios) or defined(windows) or defined(macosx)):
  import std/dynlib
import gfx

type
  GstMiniObjectHead = object
    ## (the start of every GstMessage, as gstminiobject.h lays it out: its type is after it)
    gtype: csize_t
    refcount, lockstate: cint
    flags: cuint
    copy, dispose, free: pointer
    nQdata: cuint
    qdata: pointer
  GstMapInfo = object
    memory: pointer
    flags: cint
    data: ptr UncheckedArray[uint8]
    size, maxsize: csize_t
    userData: array[4, pointer]
    reserved: array[4, pointer]
  DmaFrame* = object
    ## (0.99.22, Linux) A video's picture the decoder left in the GPU's memory, as dma-buf
    ## planes: read in place by OpenGL (`videotexture.setDmabufVideo`), not copied through the CPU.
    w*, h*: int
    fourcc*: uint32           ## its DRM format: 'NV12', 'P010', 'XR24'...
    modifier*: uint64         ## its DRM layout (a GPU's tiling; 0 rows as they are)
    hasModifier*: bool        ## (GStreamer 1.24's DMA_DRM says it; before: rows as they are)
    planes*: int
    fd*: array[4, cint]
    offset*, pitch*: array[4, int]
    stamp*: int               ## (one more each new picture: 0 none yet)
  GstPlayer* = ref object
    ## A file playing through GStreamer: its picture (video), where it is.
    pipe, sink, bus: pointer
    frame*: Bitmap           ## the latest picture of a video (nil: none yet)
    dma*: DmaFrame           ## (0.99.22) the latest, in the GPU's memory (`gstOpen(dmabuf = true)`)
    dmaSample: pointer       # (its sample, held while it is drawn)
    ended*: bool             ## it played to the end
    failed*: bool            ## GStreamer could not play it
    video: bool
    posterPending: bool
    volume: float
    rate: float              # (the speed: 1 as recorded)
    eq: pointer              # (a sound's equalizer: equalizer-10bands, when asked for)

var
  loaded = 0                 # 0 not tried, 1 there, -1 not there
  gstInit: proc (argc, argv: pointer) {.cdecl, gcsafe.}
  makeElement: proc (factory, name: cstring): pointer {.cdecl, gcsafe.}
  setState: proc (e: pointer; state: cint): cint {.cdecl, gcsafe.}
  getState: proc (e: pointer; state, pending: ptr cint; timeout: uint64): cint {.cdecl, gcsafe.}
  queryPos, queryDur: proc (e: pointer; fmt: cint; v: ptr int64): cint {.cdecl, gcsafe.}
  seekSimple: proc (e: pointer; fmt, flags: cint; pos: int64): cint {.cdecl, gcsafe.}
  seekFull: proc (e: pointer; rate: cdouble; fmt, flags, startType: cint; start: int64;
                  stopType: cint; stop: int64): cint {.cdecl, gcsafe.}
  getBus: proc (e: pointer): pointer {.cdecl, gcsafe.}
  popFiltered: proc (bus: pointer; types: cint): pointer {.cdecl, gcsafe.}
  miniUnref, objUnref, gFree: proc (o: pointer) {.cdecl, gcsafe.}
  toUri: proc (path: cstring; err: ptr pointer): cstring {.cdecl, gcsafe.}
  capsFrom: proc (s: cstring): pointer {.cdecl, gcsafe.}
  sampleBuffer, sampleCaps: proc (s: pointer): pointer {.cdecl, gcsafe.}
  bufMap: proc (b: pointer; info: ptr GstMapInfo; flags: cint): cint {.cdecl, gcsafe.}
  bufUnmap: proc (b: pointer; info: ptr GstMapInfo) {.cdecl, gcsafe.}
  capsStruct: proc (c: pointer; i: cuint): pointer {.cdecl, gcsafe.}
  structInt: proc (s: pointer; field: cstring; v: ptr cint): cint {.cdecl, gcsafe.}
  pullSample, pullPreroll: proc (sink: pointer; timeout: uint64): pointer {.cdecl, gcsafe.}
  objSet: proc (o: pointer; name: cstring) {.cdecl, varargs, gcsafe.}
  parseBin: proc (desc: cstring; ghost: cint; err: ptr pointer): pointer {.cdecl, gcsafe.}
  binByName: proc (bin: pointer; name: cstring): pointer {.cdecl, gcsafe.}
  factoryFind: proc (name: cstring): pointer {.cdecl, gcsafe.}
  getRank: proc (f: pointer): cuint {.cdecl, gcsafe.}
  setRank: proc (f: pointer; rank: cuint) {.cdecl, gcsafe.}
  # (0.99.22: a picture in dma-bufs -- not needed to play)
  capsFeatures: proc (c: pointer; i: cuint): pointer {.cdecl, gcsafe.}
  featuresHas: proc (f: pointer; name: cstring): cint {.cdecl, gcsafe.}
  structString: proc (s: pointer; field: cstring): cstring {.cdecl, gcsafe.}
  findMemory: proc (b: pointer; offset, size: csize_t; idx, length: ptr cuint;
                    skip: ptr csize_t): cint {.cdecl, gcsafe.}
  peekMemory: proc (b: pointer; idx: cuint): pointer {.cdecl, gcsafe.}
  dmabufFd: proc (mem: pointer): cint {.cdecl, gcsafe.}
  isDmabuf: proc (mem: pointer): cint {.cdecl, gcsafe.}
  videoMeta: proc (b: pointer): pointer {.cdecl, gcsafe.}

const
  FormatTime = 3
  StateNull = 1
  StatePaused = 3
  StatePlaying = 4
  MsgEos = 1
  MsgError = 2

when not (androidApp or defined(ios) or defined(windows) or defined(macosx)):
  import std/locks
  var gstLock: Lock
  initLock(gstLock)

proc loadGst(): bool =
  ## (GStreamer's functions found, GStreamer started: the first time
  ## takes a moment -- its plugins looked through)
  when androidApp or defined(ios) or defined(windows) or defined(macosx):
    return false
  else:
    let core = loadLib("libgstreamer-1.0.so.0")
    let app = loadLib("libgstapp-1.0.so.0")
    let gobj = loadLib("libgobject-2.0.so.0")
    let glib = loadLib("libglib-2.0.so.0")
    if core == nil or app == nil or gobj == nil or glib == nil: return false
    template get(lib, v, name: untyped) =
      v = cast[typeof(v)](lib.symAddr(name))
      if v == nil: return false
    get(core, gstInit, "gst_init")
    get(core, makeElement, "gst_element_factory_make")
    get(core, setState, "gst_element_set_state")
    get(core, getState, "gst_element_get_state")
    get(core, queryPos, "gst_element_query_position")
    get(core, queryDur, "gst_element_query_duration")
    get(core, seekSimple, "gst_element_seek_simple")
    get(core, seekFull, "gst_element_seek")
    get(core, getBus, "gst_element_get_bus")
    get(core, popFiltered, "gst_bus_pop_filtered")
    get(core, miniUnref, "gst_mini_object_unref")
    get(core, objUnref, "gst_object_unref")
    get(core, toUri, "gst_filename_to_uri")
    get(core, capsFrom, "gst_caps_from_string")
    get(core, sampleBuffer, "gst_sample_get_buffer")
    get(core, sampleCaps, "gst_sample_get_caps")
    get(core, bufMap, "gst_buffer_map")
    get(core, bufUnmap, "gst_buffer_unmap")
    get(core, capsStruct, "gst_caps_get_structure")
    get(core, structInt, "gst_structure_get_int")
    get(app, pullSample, "gst_app_sink_try_pull_sample")
    get(app, pullPreroll, "gst_app_sink_try_pull_preroll")
    get(gobj, objSet, "g_object_set")
    get(glib, gFree, "g_free")
    # (the equalizer's: not needed to play)
    parseBin = cast[typeof(parseBin)](core.symAddr("gst_parse_bin_from_description"))
    binByName = cast[typeof(binByName)](core.symAddr("gst_bin_get_by_name"))
    factoryFind = cast[typeof(factoryFind)](core.symAddr("gst_element_factory_find"))
    getRank = cast[typeof(getRank)](core.symAddr("gst_plugin_feature_get_rank"))
    setRank = cast[typeof(setRank)](core.symAddr("gst_plugin_feature_set_rank"))
    capsFeatures = cast[typeof(capsFeatures)](core.symAddr("gst_caps_get_features"))
    featuresHas = cast[typeof(featuresHas)](core.symAddr("gst_caps_features_contains"))
    structString = cast[typeof(structString)](core.symAddr("gst_structure_get_string"))
    findMemory = cast[typeof(findMemory)](core.symAddr("gst_buffer_find_memory"))
    peekMemory = cast[typeof(peekMemory)](core.symAddr("gst_buffer_peek_memory"))
    let alloc = loadLib("libgstallocators-1.0.so.0")
    let vid = loadLib("libgstvideo-1.0.so.0")
    if alloc != nil:
      dmabufFd = cast[typeof(dmabufFd)](alloc.symAddr("gst_dmabuf_memory_get_fd"))
      isDmabuf = cast[typeof(isDmabuf)](alloc.symAddr("gst_is_dmabuf_memory"))
    if vid != nil: videoMeta = cast[typeof(videoMeta)](vid.symAddr("gst_buffer_get_video_meta"))
    gstInit(nil, nil)
    true

proc gstAvailable*(): bool {.gcsafe.} =
  ## GStreamer (with its app library) is on this system. The first call
  ## starts it (any thread may make it: the others wait).
  when androidApp or defined(ios) or defined(windows) or defined(macosx):
    return false
  else:
    {.cast(gcsafe).}:
      if loaded != 0: return loaded == 1
      withLock gstLock:
        if loaded == 0: loaded = (if loadGst(): 1 else: -1)
      loaded == 1

proc close*(p: GstPlayer) =
  ## Stops it and lets it go.
  if p == nil or p.pipe == nil: return
  if p.dmaSample != nil:
    miniUnref(p.dmaSample)
    p.dmaSample = nil
  discard setState(p.pipe, StateNull)
  if p.eq != nil: objUnref(p.eq)
  p.eq = nil
  if p.bus != nil: objUnref(p.bus)
  objUnref(p.pipe)
  p.pipe = nil
  p.bus = nil
  p.sink = nil

proc systemAudioSinkIn(rt: string): string =
  ## The sound output to ask for: PulseAudio (or PipeWire's) when its
  ## server is there, else ALSA when there are sound cards, else none (a
  ## machine without sound plays its videos silent -- GStreamer's own
  ## choice may try a sink that ends the program there). `rt`: $XDG_RUNTIME_DIR, where the servers' sockets are.
  if getEnv("PULSE_SERVER").len > 0 or (rt.len > 0 and isThere(rt / "pulse" / "native")):
    "pulsesink"
  elif rt.len > 0 and isThere(rt / "pipewire-0"): "pipewiresink"
  elif dirExists("/dev/snd"): "alsasink"
  else: "fakesink"

proc systemAudioSink(): string = systemAudioSinkIn(getEnv("XDG_RUNTIME_DIR"))

proc gstEqualizerAvailable*(): bool =
  ## GStreamer is here with its 10-band equalizer (gst-plugins-good's equalizer-10bands).
  if not gstAvailable() or parseBin == nil or binByName == nil or factoryFind == nil: return false
  let f = factoryFind("equalizer-10bands")
  if f == nil: return false
  objUnref(f)
  true

proc gstDmabufReady*(): bool =
  ## (0.99.22) GStreamer can hand a video's pictures as dma-bufs here (`gstOpen(dmabuf = true)`).
  gstAvailable() and capsFeatures != nil and featuresHas != nil and structString != nil and
    findMemory != nil and peekMemory != nil and dmabufFd != nil and isDmabuf != nil and videoMeta != nil

var gstDmabufNext* = false
  ## (0.99.22) The next `gstOpen` of a video asks for dma-bufs (`retroui/media`'s window video, when
  ## `videotexture.setDmabufVideo` can draw them), then it is false again.

proc gstDemuxersRanked*(): int =
  ## (0.99.27, issue #12) The streams' demuxers of GStreamer 1.22 on -- hlsdemux2, dashdemux2,
  ## mssdemux2 -- ranked over the old ones (PRIMARY + 1 at least), where something had put them
  ## under (GST_PLUGIN_FEATURE_RANK, a distribution's choice): how many were raised; -1 where there
  ## is no hlsdemux2 (GStreamer before 1.22, or not there: a stream is played by playbin).
  if not gstAvailable() or factoryFind == nil: return -1
  let f = factoryFind("hlsdemux2")
  if f == nil: return -1
  objUnref(f)
  if getRank == nil or setRank == nil: return 0
  for (newer, older) in [("hlsdemux2", "hlsdemux"), ("dashdemux2", "dashdemux"),
                         ("mssdemux2", "mssdemux")]:
    let n = factoryFind(newer.cstring)
    if n == nil: continue
    let o = factoryFind(older.cstring)
    let floor = max(257'u32, (if o != nil: getRank(o) + 1 else: 0'u32))   # (PRIMARY + 1)
    if getRank(n) < floor:
      setRank(n, floor)
      inc result
    if o != nil: objUnref(o)
    objUnref(n)

proc gstDemuxerRank*(name: string): int =
  ## (0.99.27) A GStreamer element's rank (`gstDemuxersRanked`'s), -1 where it is not there.
  if not gstAvailable() or factoryFind == nil or getRank == nil: return -1
  let f = factoryFind(name.cstring)
  if f == nil: return -1
  result = int(getRank(f))
  objUnref(f)

proc gstOpen*(path: string; video: bool; audioSink = ""; equalizer = false;
              dmabuf = gstDmabufNext): GstPlayer =
  ## `path` ready to play (paused on its first picture); nil when
  ## GStreamer is not there or cannot make the player. `audioSink`: an
  ## element for the sound ("fakesink": none; "" the system's). `equalizer`: a sound with an
  ## equalizer of 10 bands (`setEqualizer`), where GStreamer has one. `dmabuf` (0.99.22, a
  ## video): its pictures in `dma` where the decoder can leave them in the GPU's memory (a VA-API
  ## one), else in `frame` as before.
  gstDmabufNext = false
  let l = path.toLowerAscii
  let stream = l.startsWith("http://") or l.startsWith("https://") or l.startsWith("rtsp://")
  if not gstAvailable() or not (stream or fileExists(path)): return nil
  # (0.99.20, issue #12) A stream is played by playbin3 where GStreamer has its HLS demuxer of
  # 1.22 on (hlsdemux2): playbin's own grew some 10 MB a minute on a live stream, hours of TV to
  # gigabytes, where playbin3 stays the same size. A file, and an older GStreamer: playbin.
  # (0.99.27) Measured on a live HLS stream of this machine's: playbin3 with hlsdemux2 1 MB a
  # minute at first, then flat; playbin with the old hlsdemux 8 MB a minute; playbin3 with the old
  # one 50 MB a minute -- 3 GB an hour, the issue's "many GB" -- which is what a GStreamer that has
  # hlsdemux2 but ranks it under the old one (a distribution's choice, GST_PLUGIN_FEATURE_RANK)
  # gave. So the new demuxers are ranked over the old ones here before playbin3 is made.
  var pipe: pointer
  if stream and gstDemuxersRanked() >= 0: pipe = makeElement("playbin3", nil)
  if pipe == nil: pipe = makeElement("playbin", nil)
  if pipe == nil: return nil
  result = GstPlayer(pipe: pipe, video: video, volume: 1.0, rate: 1.0)
  if stream:
    # (a web address: playbin fetches it, HLS and DASH too where the
    #  plugins are there)
    objSet(pipe, "uri", path.cstring, nil)
  else:
    var err: pointer
    let uri = toUri(path.absolutePath.cstring, addr err)
    if uri == nil:
      objUnref(pipe)
      result = nil; return
    objSet(pipe, "uri", uri, nil)
    gFree(uri)
  if video:
    let sink = makeElement("appsink", nil)
    if sink != nil:
      const Own = cstring"video/x-raw,format=BGRx"
      const Either = cstring"video/x-raw(memory:DMABuf); video/x-raw,format=BGRx"
      let caps = capsFrom(if dmabuf and gstDmabufReady(): Either else: Own)
      objSet(sink, "caps", caps, nil)
      miniUnref(caps)
      objSet(sink, "max-buffers", cint(2), nil)
      objSet(sink, "drop", cint(1), nil)
      objSet(pipe, "video-sink", sink, nil)    # (playbin keeps it)
      result.sink = sink
  else:
    let fake = makeElement("fakesink", nil)
    if fake != nil: objSet(pipe, "video-sink", fake, nil)
    # (a voice faster or slower keeps its pitch: `setRate`; the equalizer after it)
    var filter: pointer
    if equalizer and gstEqualizerAvailable():
      var err: pointer
      filter = parseBin("scaletempo ! audioconvert ! equalizer-10bands name=eq ! audioconvert",
                        1, addr err)
      if err != nil: filter = nil
      if filter != nil: result.eq = binByName(filter, "eq")
    if filter == nil: filter = makeElement("scaletempo", nil)
    if filter != nil: objSet(pipe, "audio-filter", filter, nil)
  let wanted = if audioSink.len > 0: audioSink else: systemAudioSink()
  var a = makeElement(wanted.cstring, nil)
  if a == nil and audioSink.len == 0 and wanted != "alsasink" and dirExists("/dev/snd"):
    a = makeElement("alsasink", nil)
  if a != nil: objSet(pipe, "audio-sink", a, nil)
  result.bus = getBus(pipe)
  if setState(pipe, StatePaused) == 0:       # GST_STATE_CHANGE_FAILURE
    result.close()
    result = nil; return

proc play*(p: GstPlayer) =
  ## Plays (on from where it is).
  if p != nil and p.pipe != nil:
    p.ended = false
    if p.posterPending:
      p.posterPending = false
      objSet(p.pipe, "volume", cdouble(p.volume), nil)
    discard setState(p.pipe, StatePlaying)

proc pause*(p: GstPlayer) =
  ## Pauses where it is.
  if p != nil and p.pipe != nil: discard setState(p.pipe, StatePaused)

proc waitReady*(p: GstPlayer; ms: int): bool =
  ## Waits up to `ms` until it is paused or playing (its first picture is
  ## there); false when it failed.
  if p == nil or p.pipe == nil: return false
  var st, pend: cint
  getState(p.pipe, addr st, addr pend, uint64(ms) * 1_000_000) != 0 and
    st in [StatePaused.cint, StatePlaying.cint]

proc playing*(p: GstPlayer): bool =
  ## It is playing (or about to).
  if p == nil or p.pipe == nil: return false
  var st, pend: cint
  discard getState(p.pipe, addr st, addr pend, 0)
  st == StatePlaying or pend == StatePlaying

proc positionMs*(p: GstPlayer): int =
  ## Where it is, in milliseconds (0 when not known).
  if p == nil or p.pipe == nil: return 0
  var v: int64
  if queryPos(p.pipe, FormatTime, addr v) != 0 and v >= 0: int(v div 1_000_000) else: 0

proc durationMs*(p: GstPlayer): int =
  ## How long it is, in milliseconds (0 when not known).
  if p == nil or p.pipe == nil: return 0
  var v: int64
  if queryDur(p.pipe, FormatTime, addr v) != 0 and v >= 0: int(v div 1_000_000) else: 0

proc seekMs*(p: GstPlayer; ms: int) =
  ## Goes to `ms` milliseconds (the nearest key frame).
  if p != nil and p.pipe != nil:
    p.ended = false
    if p.rate == 1.0:
      discard seekSimple(p.pipe, FormatTime, 1 or 4, int64(max(0, ms)) * 1_000_000)  # flush, key unit
    else:
      discard seekFull(p.pipe, p.rate, FormatTime, 1 or 4, 1, int64(max(0, ms)) * 1_000_000, 0, -1)

proc setRate*(p: GstPlayer; rate: float) =
  ## The speed it plays at (0.5 .. 3; 1 as recorded); a voice keeps its
  ## pitch where GStreamer has scaletempo.
  if p == nil or p.pipe == nil: return
  let r = clamp(rate, 0.25, 4.0)
  if r == p.rate: return
  p.rate = r
  var v: int64
  let at = if queryPos(p.pipe, FormatTime, addr v) != 0 and v >= 0: v else: 0
  discard seekFull(p.pipe, r, FormatTime, 1 or 2, 1, at, 0, -1)    # flush, accurate; from here on

proc setVolume*(p: GstPlayer; v: float) =
  ## The volume (0..4; 1 is as recorded).
  if p != nil and p.pipe != nil:
    p.volume = clamp(v, 0.0, 4.0)
    if not p.posterPending: objSet(p.pipe, "volume", cdouble(p.volume), nil)

proc setEqualizer*(p: GstPlayer; gains: openArray[float]) =
  ## The equalizer's 10 bands (31 Hz, 62, 125, 250, 500, 1 k, 2 k, 4 k, 8 k, 16 k: dB, -24 .. 12;
  ## 0 flat; fewer: the rest flat) -- a sound opened with `equalizer`.
  if p == nil or p.pipe == nil or p.eq == nil: return
  for i in 0 ..< 10:
    let g = if i < gains.len: clamp(gains[i], -24.0, 12.0) else: 0.0
    objSet(p.eq, cstring("band" & $i), cdouble(g), nil)

proc showFirstPicture*(p: GstPlayer) =
  ## Gets the first picture of a video without playing it (it plays,
  ## silent, until the picture comes; `poll` then pauses it at the start).
  if p == nil or p.pipe == nil or p.sink == nil or p.frame != nil or p.dma.stamp > 0: return
  p.posterPending = true
  objSet(p.pipe, "volume", cdouble(0), nil)
  discard setState(p.pipe, StatePlaying)

proc fourccOf*(name: string): uint32 =
  ## (0.99.22) The DRM format of a dma-buf picture: GStreamer 1.24's "drm-format" ("NV12",
  ## "NV12:0x0100000000000002"), or an older one's video format ("NV12", "BGRx"); 0 none known.
  let n = name.split(':')[0]
  let drm = case n
            of "BGRx": "XR24"
            of "BGRA": "AR24"
            of "RGBx": "XB24"
            of "RGBA": "AB24"
            of "I420": "YU12"
            of "P010_10LE": "P010"
            else: n
  if drm.len != 4 or n notin ["NV12", "P010", "P010_10LE", "XR24", "AR24", "XB24", "AB24", "BGRx",
                               "BGRA", "RGBx", "RGBA", "YU12", "I420", "YV12"]: return 0
  uint32(drm[0]) or (uint32(drm[1]) shl 8) or (uint32(drm[2]) shl 16) or (uint32(drm[3]) shl 24)

proc modifierOf*(name: string): tuple[has: bool; m: uint64] =
  ## (0.99.22) The DRM layout after the format in GStreamer 1.24's "drm-format" (none: rows as
  ## they are).
  let i = name.find(":0x")
  if i < 0: return (false, 0'u64)
  try: (true, fromHex[uint64](name[i + 3 .. ^1]))
  except ValueError: (false, 0'u64)

proc takeDma(p: GstPlayer; sample, buf, st: pointer; w, h: int): bool =
  ## (a dma-buf picture: its planes found -- the sample held for drawing; false: not one known)
  let f = structString(st, "drm-format")
  let name = if f != nil: $f
             else: (let g = structString(st, "format"); if g != nil: $g else: "")
  let fourcc = fourccOf(name)
  let meta = videoMeta(buf)
  if fourcc == 0 or meta == nil: return false
  # (GstVideoMeta: GstMeta, its buffer, flags, format, id, width, height, n_planes, offset[4],
  # stride[4] -- as gstvideometa.h lays it out)
  let planes = int(cast[ptr cuint](cast[uint](meta) + 44)[])
  if planes notin 1 .. 4: return false
  var d = DmaFrame(w: w, h: h, fourcc: fourcc, planes: planes, stamp: p.dma.stamp + 1)
  (d.hasModifier, d.modifier) = modifierOf(name)
  for i in 0 ..< planes:
    let off = cast[ptr csize_t](cast[uint](meta) + 48 + uint(8 * i))[]
    d.pitch[i] = int(cast[ptr cint](cast[uint](meta) + 80 + uint(4 * i))[])
    var idx, length: cuint
    var skip: csize_t
    if findMemory(buf, off, 1, addr idx, addr length, addr skip) == 0: return false
    let mem = peekMemory(buf, idx)
    if mem == nil or isDmabuf(mem) == 0: return false
    d.fd[i] = dmabufFd(mem)
    # (GstMemory: a GstMiniObject, its allocator, parent, maxsize, align, offset)
    d.offset[i] = int(skip) + int(cast[ptr csize_t](cast[uint](mem) + uint(sizeof(GstMiniObjectHead)) + 32)[])
    if d.fd[i] < 0: return false
  if p.dmaSample != nil: miniUnref(p.dmaSample)
  p.dmaSample = sample
  p.dma = d
  true

proc takeSample(p: GstPlayer; sample: pointer) =
  if sample == nil: return
  let buf = sampleBuffer(sample)
  let caps = sampleCaps(sample)
  var w, h: cint
  if buf != nil and caps != nil and capsFeatures != nil and featuresHas != nil and
     (let ft = capsFeatures(caps, 0); ft != nil and featuresHas(ft, "memory:DMABuf") != 0):
    let st = capsStruct(caps, 0)
    if st != nil and structInt(st, "width", addr w) != 0 and structInt(st, "height", addr h) != 0 and
       w > 0 and h > 0 and w <= 8192 and h <= 8192 and gstDmabufReady() and
       p.takeDma(sample, buf, st, w, h):
      return                                 # (held: let go when the next comes, or closed)
    miniUnref(sample)
    return
  if buf != nil and caps != nil:
    let st = capsStruct(caps, 0)
    if st != nil and structInt(st, "width", addr w) != 0 and structInt(st, "height", addr h) != 0 and
       w > 0 and h > 0 and w <= 8192 and h <= 8192:
      var info: GstMapInfo
      if bufMap(buf, addr info, 1) != 0:
        let n = int(w) * int(h)
        if int(info.size) >= n * 4:
          if p.frame == nil or p.frame.w != w or p.frame.h != h: p.frame = newBitmap(w, h)
          # (BGRx is the kit's own pixel, read a word at a time, its alpha made whole -- 0.99.22:
          # not put together a byte at a time: a 1080p picture 3 times faster)
          let d = cast[ptr UncheckedArray[uint32]](info.data)
          let px = cast[ptr UncheckedArray[uint32]](addr p.frame.px[0])
          for i in 0 ..< n: px[i] = d[i] or 0xFF000000'u32
          p.frame.opaque = true
          p.frame.changed()
        bufUnmap(buf, addr info)
  miniUnref(sample)

proc poll*(p: GstPlayer): bool =
  ## Takes what happened: the end, an error, a new picture (then true).
  if p == nil or p.pipe == nil: return false
  if p.bus != nil:
    # (0.99.18: the end and an error asked together -- the bus lets go of every other message
    # before the first it is asked for, and asked for the end first it let an error go unseen)
    var m = popFiltered(p.bus, MsgEos or MsgError)
    while m != nil:
      # (GstMessage: a GstMiniObject, then its type)
      let kind = cast[ptr cint](cast[uint](m) + uint(sizeof(GstMiniObjectHead)))[]
      if kind == MsgError: p.failed = true else: p.ended = true
      miniUnref(m)
      m = popFiltered(p.bus, MsgEos or MsgError)
  if p.sink != nil:
    var s = pullSample(p.sink, 0)
    var got = false
    while s != nil:                          # (only the newest one is shown)
      p.takeSample(s)
      got = true
      s = pullSample(p.sink, 0)
    if not got and p.frame == nil and p.dma.stamp == 0:
      let pre = pullPreroll(p.sink, 0)
      if pre != nil:
        p.takeSample(pre)
        got = true
    result = got
    if got and p.posterPending:
      p.posterPending = false
      discard setState(p.pipe, StatePaused)
      discard seekSimple(p.pipe, FormatTime, 1 or 4, 0)
      objSet(p.pipe, "volume", cdouble(p.volume), nil)
