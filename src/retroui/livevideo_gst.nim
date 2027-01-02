## (included by livevideo) Linux, BSD, Termux: GStreamer. The packets go into an appsrc, the pictures come out of an appsink
## that keeps one, each copied on GStreamer's own thread as it is made. The chip's decoders first -- VA-API, NVIDIA's,
## V4L2 --, each tried and the next taken when it does not start or stops; then the processor's.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

import std/dynlib
import mediagst

type
  GstMap = object
    memory: pointer
    flags: cint
    data: ptr UncheckedArray[uint8]
    size, maxsize: csize_t
    userData, reserved: array[4, pointer]
  GstBuf = object
    ## (the start of a GstBuffer, as gstbuffer.h lays it out)
    gtype: csize_t
    refcount, lockstate: cint
    flags: cuint
    copy, dispose, free: pointer
    nQdata: cuint
    qdata: pointer
    pool: pointer
    pts, dts, duration: uint64

var
  lvState = 0
  lvParse: proc (desc: cstring; err: ptr pointer): pointer {.cdecl, gcsafe, raises: [].}
  lvByName: proc (bin: pointer; name: cstring): pointer {.cdecl, gcsafe, raises: [].}
  lvState2: proc (e: pointer; state: cint): cint {.cdecl, gcsafe, raises: [].}
  lvGetState: proc (e: pointer; state, pending: ptr cint; timeout: uint64): cint {.cdecl, gcsafe, raises: [].}
  lvUnref, lvMiniUnref, lvErrFree: proc (o: pointer) {.cdecl, gcsafe, raises: [].}
  lvFind: proc (name: cstring): pointer {.cdecl, gcsafe, raises: [].}
  lvNewBuf: proc (alloc: pointer; size: csize_t; params: pointer): ptr GstBuf {.cdecl, gcsafe, raises: [].}
  lvFill: proc (b: pointer; at: csize_t; src: pointer; n: csize_t): csize_t {.cdecl, gcsafe, raises: [].}
  lvPush: proc (src, buf: pointer): cint {.cdecl, gcsafe, raises: [].}
  lvPull: proc (sink: pointer; timeout: uint64): pointer {.cdecl, gcsafe, raises: [].}
  lvBuffer, lvCaps: proc (s: pointer): pointer {.cdecl, gcsafe, raises: [].}
  lvStruct: proc (c: pointer; i: cuint): pointer {.cdecl, gcsafe, raises: [].}
  lvInt: proc (s: pointer; field: cstring; v: ptr cint): cint {.cdecl, gcsafe, raises: [].}
  lvMapIt: proc (b: pointer; info: ptr GstMap; flags: cint): cint {.cdecl, gcsafe, raises: [].}
  lvUnmap: proc (b: pointer; info: ptr GstMap) {.cdecl, gcsafe, raises: [].}
  lvConnect: proc (o: pointer; signal: cstring; cb, data, gone: pointer; flags: cint): culong {.cdecl, gcsafe, raises: [].}
  lvBus: proc (e: pointer): pointer {.cdecl, gcsafe, raises: [].}
  lvPop: proc (bus: pointer; types: cint): pointer {.cdecl, gcsafe, raises: [].}

const
  Decoders264 = ["vah264lpdec", "vah264dec", "nvh264dec", "vaapih264dec", "v4l2slh264dec", "v4l2h264dec", "avdec_h264",
                 "openh264dec"]
  Decoders265 = ["vah265lpdec", "vah265dec", "nvh265dec", "vaapih265dec", "v4l2slh265dec", "v4l2h265dec", "avdec_h265",
                 "libde265dec"]

var liveDecoders*: seq[string]
  ## (Linux) The GStreamer decoders a live video tries, in order, in place of the kit's own list; empty: the kit's.

proc loadLive(): bool =
  if lvState == 0:
    lvState = -1
    if not gstAvailable(): return false
    let core = loadLib("libgstreamer-1.0.so.0")
    let app = loadLib("libgstapp-1.0.so.0")
    let gobj = loadLib("libgobject-2.0.so.0")
    let glib = loadLib("libglib-2.0.so.0")
    template get(lib, v, name: untyped) =
      v = cast[typeof(v)](lib.symAddr(name))
      if v == nil: return false
    get(core, lvParse, "gst_parse_launch")
    get(core, lvByName, "gst_bin_get_by_name")
    get(core, lvState2, "gst_element_set_state")
    get(core, lvGetState, "gst_element_get_state")
    get(core, lvUnref, "gst_object_unref")
    get(core, lvMiniUnref, "gst_mini_object_unref")
    get(core, lvFind, "gst_element_factory_find")
    get(core, lvNewBuf, "gst_buffer_new_allocate")
    get(core, lvFill, "gst_buffer_fill")
    get(core, lvBuffer, "gst_sample_get_buffer")
    get(core, lvCaps, "gst_sample_get_caps")
    get(core, lvStruct, "gst_caps_get_structure")
    get(core, lvInt, "gst_structure_get_int")
    get(core, lvMapIt, "gst_buffer_map")
    get(core, lvUnmap, "gst_buffer_unmap")
    get(core, lvBus, "gst_element_get_bus")
    get(core, lvPop, "gst_bus_pop_filtered")
    get(app, lvPush, "gst_app_src_push_buffer")
    get(app, lvPull, "gst_app_sink_try_pull_sample")
    get(gobj, lvConnect, "g_signal_connect_data")
    get(glib, lvErrFree, "g_error_free")
    lvState = 1
  lvState == 1

proc hasElement(name: string): bool =
  let f = lvFind(name.cstring)
  result = f != nil
  if f != nil: lvUnref(f)

proc candidates(codec: LiveCodec): seq[string] =
  if liveDecoders.len > 0: return liveDecoders
  for n in (if codec == lcH264: Decoders264 else: Decoders265):
    if hasElement(n): result.add n

proc sysReady(codec: LiveCodec): bool = loadLive() and candidates(codec).len > 0

{.push stackTrace: off, checks: off.}
proc onSample(sink, user: pointer): cint {.cdecl, gcsafe, raises: [].} =
  ## (a picture is there: GStreamer's thread, where it is copied)
  let sh = cast[ptr Shared](user)
  let s = lvPull(sink, 0)
  if s == nil: return 0
  let b = cast[ptr GstBuf](lvBuffer(s))
  let caps = lvCaps(s)
  var w, h: cint
  if b != nil and caps != nil:
    let st = lvStruct(caps, 0)
    discard lvInt(st, "width", addr w)
    discard lvInt(st, "height", addr h)
  var m: GstMap
  if w > 0 and h > 0 and not atomicLoadN(addr sh.stop, ATOMIC_ACQUIRE) and lvMapIt(b, addr m, 1) != 0:
    let total = int(w) * int(h)
    if int(m.size) >= total * 4:
      let src = cast[ptr UncheckedArray[uint32]](m.data)
      let d = backFor(sh, int(w), int(h))
      for i in 0 ..< total: d[i] = src[i] or 0xFF000000'u32
      try: deliver(sh, int64(b.pts div 1_000_000))
      except Exception: discard
    lvUnmap(b, addr m)
  lvMiniUnref(s)
  0
{.pop.}

proc letGoPipe(sh: ptr Shared) =
  # (the pipe's threads end here: none of them waits for the lock but for a moment, so it is not held)
  var pipe, src, bus: pointer
  locked sh:
    pipe = sh.dev
    src = sh.dev2
    bus = sh.dev3
    sh.dev = nil
    sh.dev2 = nil
    sh.dev3 = nil
  if src != nil: lvUnref(src)
  if bus != nil: lvUnref(bus)
  if pipe != nil:
    discard lvState2(pipe, 1)
    lvUnref(pipe)

proc startPipe(v: LiveVideo; decoder: string): bool =
  let codec = v.sh.codec
  let kind = if codec == lcH264: "h264" else: "h265"
  let parser = if hasElement(kind & "parse"): kind & "parse ! " else: ""
  let line = "appsrc name=in is-live=true format=time block=false max-bytes=0 caps=video/x-" & kind &
             ",stream-format=byte-stream,alignment=au ! " & parser & decoder &
             " ! videoconvert ! appsink name=out max-buffers=1 drop=true sync=false emit-signals=true " &
             "caps=video/x-raw,format=BGRx"
  var err: pointer
  let pipe = lvParse(line.cstring, addr err)
  if err != nil:
    lvErrFree(err)
    if pipe != nil: lvUnref(pipe)
    return false
  if pipe == nil: return false
  let src = lvByName(pipe, "in")
  let sink = lvByName(pipe, "out")
  if src == nil or sink == nil or lvState2(pipe, 2) == 0:       # (READY: a decoder with no device says no here)
    discard lvState2(pipe, 1)
    if src != nil: lvUnref(src)
    if sink != nil: lvUnref(sink)
    lvUnref(pipe)
    return false
  discard lvConnect(sink, "new-sample", cast[pointer](onSample), v.sh, nil, 0)
  lvUnref(sink)
  if lvState2(pipe, 4) == 0:
    discard lvState2(pipe, 1)
    lvUnref(src)
    lvUnref(pipe)
    return false
  locked v.sh:
    v.sh.dev = pipe
    v.sh.dev2 = src
    v.sh.dev3 = lvBus(pipe)
    put(v.sh.name, decoder.cstring)
  true

proc nextDecoder(v: LiveVideo) =
  ## (the next of the list that starts; none: said)
  let list = candidates(v.sh.codec)
  while v.sh.usedTurn < list.len:
    let d = list[v.sh.usedTurn]
    inc v.sh.usedTurn
    if startPipe(v, d): return
  fail(v.sh, (if v.sh.codec == lcH264: cstring"No H.264 decoder works here." else: cstring"No H.265 decoder works here."))

proc sysOpen(v: LiveVideo) =
  if not loadLive():
    put(v.sh.error, "Live video needs GStreamer (gst-plugins-base, -good, -bad and gst-libav).")
  elif candidates(v.sh.codec).len == 0:
    put(v.sh.error, if v.sh.codec == lcH264: cstring"GStreamer has no H.264 decoder here (gst-libav has one)."
                    else: cstring"GStreamer has no H.265 decoder here (gst-libav has one).")
  else: nextDecoder(v)

proc sysPush(v: LiveVideo; head: int; p: ptr UncheckedArray[byte]; len: int; key: bool; n: int64): bool =
  let b = lvNewBuf(nil, csize_t(head + len), nil)
  if b == nil: return false
  if head > 0: discard lvFill(b, 0, addr v.sets[0], csize_t(head))
  discard lvFill(b, csize_t(head), p, csize_t(len))
  b.pts = uint64(n) * 1_000_000
  b.dts = b.pts
  # (held while the pipe is not let go of from the other side)
  locked v.sh:
    if v.sh.dev2 != nil:
      result = lvPush(v.sh.dev2, b) == 0
    else: lvMiniUnref(b)

proc sysLevel(v: LiveVideo): int =
  ## (the packets with no picture yet, a decoder's own depth among them)
  locked v.sh: result = max(0, int(v.sh.fed - v.sh.got))

proc sysShut(v: LiveVideo) = letGoPipe(v.sh)

proc sysTend(v: LiveVideo) =
  ## (a decoder that stopped -- a driver that takes this stream and then does not --: the next one, from a key picture)
  if v.sh.dev3 == nil: return
  let m = lvPop(v.sh.dev3, 2)
  if m == nil: return
  lvMiniUnref(m)
  letGoPipe(v.sh)
  nextDecoder(v)
  locked v.sh:
    v.sh.got = v.sh.fed
    v.sh.wantKey = true
