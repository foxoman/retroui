## (included by mediasession) Windows 10 (1809) and later: the other apps' media sessions -- what
## plays in each, where it is, its buttons, its picture -- through Windows' runtime
## (GlobalSystemMediaTransportControlsSessionManager): nothing linked. A session's answers that
## come later (its title, its picture) are waited for a little on the app's thread.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import wincom
import uirelays/drivers/winimport

const
  IidSessionStatics = guid"2050c4ee-11a0-57de-aed7-c97c70338245"
  IidAsyncInfo = guid"00000036-0000-0000-c000-000000000046"
  IidStream = guid"0000000c-0000-0000-c000-000000000046"          # IStream

proc sleepMs(ms: uint32) {.stdcall, winapi: "kernel32", importc: "Sleep".}

var
  sessionManager: Com
  managerTried = false

proc results(op: Com; ms = 1000): Com =
  ## (an IAsyncOperation's answer once it is done, `ms` waited at most; nil when it failed; `op`
  ## let go)
  if op == nil: return nil
  var info: Com
  if op.queryInterface(IidAsyncInfo, info):
    var st = 0'i32
    var waited = 0
    while true:
      discard info.call(7, proc (this: Com; s: ptr int32): HRESULT {.stdcall, gcsafe.})(info, addr st)
      if st != 0 or waited >= ms: break               # (0 going; 1 done, 2 cancelled, 3 failed)
      sleepMs(2)
      waited += 2
    info.release()
    if st == 1:
      discard op.call(8, proc (this: Com; r: ptr Com): HRESULT {.stdcall, gcsafe.})(op, addr result)
  op.release()

proc got(o: Com; slot: int): Com =
  ## (a getter's object, to be let go; nil when there is none)
  if o != nil: discard o.call(slot, proc (this: Com; r: ptr Com): HRESULT {.stdcall, gcsafe.})(o, addr result)

proc gotText(o: Com; slot: int): string =
  var h: pointer
  if o != nil and succeeded(o.call(slot, proc (this: Com; r: ptr pointer): HRESULT {.stdcall, gcsafe.})(o, addr h)):
    result = hstringText(h)
    freeHstring(h)

proc gotInt(o: Com; slot: int): int64 =
  if o != nil: discard o.call(slot, proc (this: Com; r: ptr int64): HRESULT {.stdcall, gcsafe.})(o, addr result)

proc gotFlag(o: Com; slot: int): bool =
  var b: uint8
  if o != nil: discard o.call(slot, proc (this: Com; r: ptr uint8): HRESULT {.stdcall, gcsafe.})(o, addr b)
  b != 0

proc manager(): Com =
  ## (the system's session manager, asked for once)
  if not managerTried:
    managerTried = true
    var statics: Com
    if winrtFactory("Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager",
                    IidSessionStatics, statics):
      sessionManager = results(got(statics, 6), 3000)              # (RequestAsync)
      statics.release()
  sessionManager

proc sessionsNow(): seq[Com] =
  ## (the sessions now, each to be let go)
  let list = got(manager(), 7)                                     # (GetSessions)
  if list == nil: return
  var n: uint32
  discard list.call(7, proc (this: Com; n: ptr uint32): HRESULT {.stdcall, gcsafe.})(list, addr n)
  for i in 0'u32 ..< n:
    var s: Com
    if succeeded(list.call(6, proc (this: Com; i: uint32; r: ptr Com): HRESULT {.stdcall, gcsafe.})(
         list, i, addr s)) and s != nil:
      result.add s
  list.release()

proc winSessions(): seq[MediaSession] =
  for c in sessionsNow():
    var s = MediaSession(id: gotText(c, 6))                        # (SourceAppUserModelId)
    s.app = windowsAppName(s.id)
    let props = results(got(c, 7))                                 # (TryGetMediaPropertiesAsync)
    if props != nil:
      s.title = gotText(props, 6)
      s.artist = gotText(props, 9)
      s.album = gotText(props, 10)
      props.release()
    let line = got(c, 8)                                           # (its timeline, 100 ns ticks)
    if line != nil:
      s.durationMs = int((gotInt(line, 7) - gotInt(line, 6)) div 10_000)
      s.positionMs = int(gotInt(line, 10) div 10_000)
      let at = gotInt(line, 11)                                    # (when: since 1601)
      s.readAt = if at > 0: float(at - 116444736000000000'i64) / 1e7 else: epochTime()
      line.release()
    let info = got(c, 9)                                           # (GetPlaybackInfo)
    if info != nil:
      s.playing = gotInt(info, 7) == 4                             # (Playing)
      let can = got(info, 6)
      if can != nil:
        s.canPlay = gotFlag(can, 6)
        s.canPause = gotFlag(can, 7)
        s.canNext = gotFlag(can, 12)
        s.canPrevious = gotFlag(can, 13)
        s.canSeek = gotFlag(can, 20)
        can.release()
      info.release()
    s.speed = if s.playing: 1.0 else: 0.0
    if s.readAt <= 0: s.readAt = epochTime()
    result.add s
    c.release()

proc sessionOf(id: string): Com =
  ## (the session of app `id` now, to be let go; nil when it is gone)
  for c in sessionsNow():
    if result == nil and gotText(c, 6) == id: result = c
    else: c.release()

proc winPress(id: string; key: MediaKey; ms, at: int) =
  let c = sessionOf(id)
  if c == nil: return
  var op: Com
  case key
  of mkSeekTo, mkSeekBy:
    let to = int64(if key == mkSeekBy: max(0, at + ms) else: ms) * 10_000
    discard c.call(24, proc (this: Com; t: int64; r: ptr Com): HRESULT {.stdcall, gcsafe.})(c, to, addr op)
  of mkRaise: discard
  else:
    let slot = case key
      of mkPlay: 10
      of mkPause: 11
      of mkStop: 12
      of mkNext: 16
      of mkPrevious: 17
      else: 20                                                     # (TryTogglePlayPauseAsync)
    op = got(c, slot)
  op.release()                                                     # (asked: not waited for)
  c.release()

proc CreateStreamOverRandomAccessStream(s: Com; iid: ptr Guid; r: ptr Com): HRESULT
  {.stdcall, winapi: "shcore", importc.}

proc winArt(id: string): string =
  ## (the session's picture: its thumbnail's stream read whole, 16 MB at most)
  let c = sessionOf(id)
  if c == nil: return
  let props = results(got(c, 7))
  c.release()
  if props == nil: return
  let thumb = got(props, 15)                                       # (Thumbnail)
  props.release()
  if thumb == nil: return
  let ras = results(got(thumb, 6))                                 # (OpenReadAsync)
  thumb.release()
  if ras == nil: return
  var stream: Com
  var iid = IidStream
  if succeeded(CreateStreamOverRandomAccessStream(ras, addr iid, addr stream)) and stream != nil:
    var buf: array[65536, char]
    while result.len < 16 * 1024 * 1024:
      var n: uint32
      if not succeeded(stream.call(3, proc (this: Com; p: pointer; n: uint32; r: ptr uint32): HRESULT
                         {.stdcall, gcsafe.})(stream, addr buf, uint32(buf.len), addr n)) or n == 0: break
      let o = result.len
      result.setLen(o + int(n))
      copyMem(addr result[o], addr buf[0], int(n))
    stream.release()
  ras.release()
