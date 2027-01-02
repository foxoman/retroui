## Sound as it comes and as it goes (0.99.62): a microphone read a piece at a time, speakers fed a piece at a time -- a
## call, a tuner, a synthesizer, a page's own sound. `recordSound` and `playSound` (`retroui/capture`, `retroui/media`) do
## files; here the samples are yours, 16 bits each, a few hundredths of a second after they were spoken.
##
## ============  ==================================  ==================================
## System        Microphone                          Speakers
## ============  ==================================  ==================================
## Linux, BSD    PulseAudio (or PipeWire's), ALSA    the same
## Windows       waveIn                              waveOut
## macOS, iOS    AudioQueue                          AudioQueue
## Android app   AAudio (Android 8 on)               AAudio
## Web page      the browser's (0.99.63), in frames  the page's Web Audio, by the kit's mixer
## ============  ==================================  ==================================
##
## Nothing is linked: each system's library is loaded the first time. The system asks the user for the microphone once; until
## the answer a stream is `waiting`, and begins by itself as it is read (an Android app: `retroapk` declares RECORD_AUDIO
## for one that names `openMicrophone`; macOS and iOS want the text in Info.plist, as for `recordSound`).
##
## .. code-block:: nim
##   let mic = openMicrophone(call = true)              # 48,000 a second, one channel
##   let out1 = openSpeaker(call = true)
##   var piece: array[960, int16]                       # 20 ms of it
##   # ... in a thread of the app's, or each frame:
##   while mic.read(piece) > 0: sendToTheOtherSide(piece)
##   discard out1.write(whatCameFromThere)
##
## One thread reads a stream and one writes it, whichever they are: no lock between them and the device.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[math, monotimes, exitprocs]
import uirelays/target
import threadstart, allow
when defined(wasm):
  import std/strutils
  import mediaaudio
  import uirelays/services
elif compileOption("threads"):
  import std/[typedthreads, dynlib]
  from std/os import sleep, getEnv

type
  Shared = object
    ## What the app's side and the device's side of a stream both see (the system's memory, no lock: counts that only go up).
    w, r: int                  ## frames put and taken so far
    claim: int                 ## a microphone's frames put, or being put this moment: what a late reader must not trust
    lost: int                  ## speakers: frames of silence put in for want of sound; microphone: frames not read in time
    took: int                  ## frames the device has taken or given
    level: int32               ## how loud the last piece was, 0 .. 32767
    cap, channels, piece: int  ## the ring's frames (a power of two), its channels, the device's piece in frames
    stop, dead, done, flows: bool
    dev: pointer
    data: ptr UncheckedArray[int16]
  SoundStream* = ref object
    ## A microphone or speakers, open (`openMicrophone`, `openSpeaker`).
    rate*, channels*: int      ## samples a second, and how many at a time (1: mono)
    error*: string             ## why there is no sound ("" when there is)
    device*: string            ## what it goes through: "pulse", "alsa", "waveout", "audioqueue", "aaudio", "webaudio"
    waiting*: bool             ## the user has not let the app listen yet: it begins as it is read, once they have
    mic, call, opened: bool
    latencyMs: int
    askedAt: int64
    sh: ptr Shared
    when compileOption("threads") and not defined(wasm):
      thread: ptr Thread[ptr Shared]

const NotHere = "No sound device gives or takes sound here."

template rd(x: int): int = atomicLoadN(addr x, ATOMIC_ACQUIRE)
template wr(x: var int; v: int) = atomicStoreN(addr x, v, ATOMIC_RELEASE)
template on(x: bool): bool = atomicLoadN(addr x, ATOMIC_ACQUIRE)
template put(x: var bool; v: bool) = atomicStoreN(addr x, v, ATOMIC_RELEASE)

{.push stackTrace: off, raises: [].}       # (run on the system's own sound threads too: nothing of Nim's memory here)

proc loudest(p: ptr UncheckedArray[int16]; n: int): int32 {.gcsafe.} =
  for i in 0 ..< n: result = max(result, abs(int32(p[i])))

proc ringPut(s: ptr Shared; p: ptr UncheckedArray[int16]; frames: int) {.gcsafe.} =
  ## The device's side of a microphone: a piece in, over the oldest when nobody read it.
  let w = s.w
  s.claim.wr w + frames
  atomicThreadFence(ATOMIC_SEQ_CST)
  for f in 0 ..< frames:
    let at = (w + f) and (s.cap - 1)
    for c in 0 ..< s.channels: s.data[at * s.channels + c] = p[f * s.channels + c]
  s.took += frames
  s.level = loudest(p, frames * s.channels)
  s.w.wr w + frames

proc ringTake(s: ptr Shared; p: ptr UncheckedArray[int16]; frames: int) {.gcsafe.} =
  ## The device's side of speakers: a piece out, silence where there is no more.
  let r = s.r
  let n = min(frames, max(0, s.w.rd - r))
  for f in 0 ..< n:
    let at = (r + f) and (s.cap - 1)
    for c in 0 ..< s.channels: p[f * s.channels + c] = s.data[at * s.channels + c]
  for i in n * s.channels ..< frames * s.channels: p[i] = 0
  if n > 0: s.flows = true
  if s.flows: s.lost += frames - n
  s.took += frames
  s.level = loudest(p, n * s.channels)
  s.r.wr r + n

{.pop.}

# ---- each system's device -----------------------------------------------------------------------------------

when defined(wasm):
  var webOut: array[8, ptr Shared]
  proc webMix(dst: ptr UncheckedArray[int16]; n: int) {.nimcall, gcsafe, raises: [].} =
    ## (the page's sound asks: each stream at the mixer's rate, added)
    {.cast(gcsafe).}:
      for s in webOut:
        if s == nil or s.stop: continue
        var one: array[2, int16]
        for f in 0 ..< n div 2:
          ringTake(s, cast[ptr UncheckedArray[int16]](addr one[0]), 1)
          dst[f * 2] = int16(clamp(int(dst[f * 2]) + int(one[0]), -32768, 32767))
          dst[f * 2 + 1] = int16(clamp(int(dst[f * 2 + 1]) + int(one[if s.channels > 1: 1 else: 0]), -32768, 32767))

  # (0.99.63) the microphone: the page's script keeps what came, `pullMic` takes it as the stream is read -- on the
  # page's own thread, in frames
  var micPiece: array[2 * 4096, int16]

  proc pullMic(s: SoundStream) =
    let id = cast[int](s.sh.dev)
    if id == 0: return
    for _ in 0 .. 15:
      let said = systemCall("mic.take", $id & " " & $cast[int](addr micPiece[0]) & " " & $(micPiece.len div s.channels)).split(' ', 2)
      if said.len < 3: return
      let n = try: parseInt(said[0]) except ValueError: 0
      s.sh.lost += (try: parseInt(said[1]) except ValueError: 0)
      s.waiting = said[2] == "waiting"
      if said[2] == "gone": s.sh.dead = true
      elif said[2] == "denied": s.error = "The app may not listen: the browser was told no."
      elif said[2].startsWith("error"): s.error = said[2][6 .. ^1]
      if n <= 0: return
      ringPut(s.sh, cast[ptr UncheckedArray[int16]](addr micPiece[0]), n)
      if n < micPiece.len div s.channels: return

  proc openDevice(s: SoundStream) =
    if s.mic:
      let id = try: parseInt(systemCall("mic.open", $s.rate & " " & $s.channels & " " & $ord(s.call) & " " & $s.sh.cap))
               except ValueError: 0
      if id == 0: s.error = NotHere
      else:
        s.sh.dev = cast[pointer](id)
        s.device = "webaudio"
        s.waiting = true
      return
    for k in 0 .. webOut.high:
      if webOut[k] == nil:
        webOut[k] = s.sh
        streamMix = webMix
        startStreamMix()
        s.device = "webaudio"
        return
    s.error = NotHere

  proc closeDevice(s: SoundStream) =
    if s.mic and s.sh.dev != nil:
      discard systemCall("mic.close", $cast[int](s.sh.dev))
      s.sh.dev = nil
      return
    for k in 0 .. webOut.high:
      if webOut[k] == s.sh: webOut[k] = nil

elif not compileOption("threads"):
  proc openDevice(s: SoundStream) = s.error = "Built without threads: no sound streams."
  proc closeDevice(s: SoundStream) = discard

elif defined(windows):
  import uirelays/drivers/winimport
  type
    WaveFormat {.packed.} = object
      tag, channels: uint16
      rate, bytesPerSec: uint32
      blockAlign, bits, cbSize: uint16
    WaveHdr = object
      data: pointer
      length, recorded: uint32
      user: uint
      flags, loops: uint32
      next: pointer
      reserved: uint
  proc waveOutOpen(h: ptr pointer; dev: uint32; f: ptr WaveFormat; cb, inst: uint; fl: uint32): uint32 {.stdcall, winapi: "winmm", importc.}
  proc waveOutPrepareHeader(h: pointer; hdr: ptr WaveHdr; n: uint32): uint32 {.stdcall, winapi: "winmm", importc.}
  proc waveOutUnprepareHeader(h: pointer; hdr: ptr WaveHdr; n: uint32): uint32 {.stdcall, winapi: "winmm", importc.}
  proc waveOutWrite(h: pointer; hdr: ptr WaveHdr; n: uint32): uint32 {.stdcall, winapi: "winmm", importc.}
  proc waveOutReset(h: pointer): uint32 {.stdcall, winapi: "winmm", importc.}
  proc waveOutClose(h: pointer): uint32 {.stdcall, winapi: "winmm", importc.}
  proc waveInOpen(h: ptr pointer; dev: uint32; f: ptr WaveFormat; cb, inst: uint; fl: uint32): uint32 {.stdcall, winapi: "winmm", importc.}
  proc waveInPrepareHeader(h: pointer; hdr: ptr WaveHdr; n: uint32): uint32 {.stdcall, winapi: "winmm", importc.}
  proc waveInUnprepareHeader(h: pointer; hdr: ptr WaveHdr; n: uint32): uint32 {.stdcall, winapi: "winmm", importc.}
  proc waveInAddBuffer(h: pointer; hdr: ptr WaveHdr; n: uint32): uint32 {.stdcall, winapi: "winmm", importc.}
  proc waveInStart(h: pointer): uint32 {.stdcall, winapi: "winmm", importc.}
  proc waveInReset(h: pointer): uint32 {.stdcall, winapi: "winmm", importc.}
  proc waveInClose(h: pointer): uint32 {.stdcall, winapi: "winmm", importc.}
  proc CreateEventW(a: pointer; manual, first: int32; name: pointer): pointer {.stdcall, winapi: "kernel32", importc.}
  proc WaitForSingleObject(h: pointer; ms: uint32): uint32 {.stdcall, winapi: "kernel32", importc.}
  proc CloseHandle(h: pointer): int32 {.stdcall, winapi: "kernel32", importc.}

  const Pieces = 4
  type WaveDev = object
    h, event: pointer
    hdrs: array[Pieces, WaveHdr]
    buf: ptr UncheckedArray[int16]

  proc waveLoop(s: ptr Shared) {.thread.} =
    ## (the stream's own thread: woken by the device as a piece is done)
    let d = cast[ptr WaveDev](s.dev)
    let mic = not s.done                       # (told by `openDevice`; `done` is the thread's end from here on)
    s.done.put false
    let n = uint32(sizeof(WaveHdr))
    while not s.stop.on:
      var any = false
      for k in 0 ..< Pieces:
        let hd = addr d.hdrs[k]
        if (hd.flags and 1) == 0: continue     # (WHDR_DONE)
        any = true
        let p = cast[ptr UncheckedArray[int16]](hd.data)
        hd.flags = hd.flags and not 1'u32
        if mic:
          ringPut(s, p, int(hd.recorded) div (2 * s.channels))
          if waveInAddBuffer(d.h, hd, n) != 0: s.dead.put true
        else:
          ringTake(s, p, s.piece)
          if waveOutWrite(d.h, hd, n) != 0: s.dead.put true
      if s.dead.on: break
      if not any: discard WaitForSingleObject(d.event, 100)
    s.done.put true

  proc closeDevice(s: SoundStream) =
    let d = cast[ptr WaveDev](s.sh.dev)
    s.sh.stop.put true
    if s.thread != nil:
      joinThread(s.thread[])
      deallocShared(s.thread)
      s.thread = nil
    if d != nil:
      if d.h != nil:
        let n = uint32(sizeof(WaveHdr))
        if s.mic:
          discard waveInReset(d.h)
          for k in 0 ..< Pieces: discard waveInUnprepareHeader(d.h, addr d.hdrs[k], n)
          discard waveInClose(d.h)
        else:
          discard waveOutReset(d.h)
          for k in 0 ..< Pieces: discard waveOutUnprepareHeader(d.h, addr d.hdrs[k], n)
          discard waveOutClose(d.h)
      if d.event != nil: discard CloseHandle(d.event)
      if d.buf != nil: deallocShared(d.buf)
      deallocShared(d)
      s.sh.dev = nil

  proc openDevice(s: SoundStream) =
    let sh = s.sh
    let d = cast[ptr WaveDev](allocShared0(sizeof(WaveDev)))
    sh.dev = d
    let size = sh.piece * sh.channels * 2
    d.buf = cast[ptr UncheckedArray[int16]](allocShared0(size * Pieces))
    d.event = CreateEventW(nil, 0, 0, nil)
    var f = WaveFormat(tag: 1, channels: uint16(s.channels), rate: uint32(s.rate), bytesPerSec: uint32(s.rate * s.channels * 2),
                       blockAlign: uint16(s.channels * 2), bits: 16)
    const byEvent = 0x50000'u32
    let n = uint32(sizeof(WaveHdr))
    if (if s.mic: waveInOpen(addr d.h, 0xFFFFFFFF'u32, addr f, cast[uint](d.event), 0, byEvent)
        else: waveOutOpen(addr d.h, 0xFFFFFFFF'u32, addr f, cast[uint](d.event), 0, byEvent)) != 0:
      d.h = nil
      closeDevice(s)
      s.error = NotHere
      return
    for k in 0 ..< Pieces:
      let hd = addr d.hdrs[k]
      hd.data = addr d.buf[k * sh.piece * sh.channels]
      hd.length = uint32(size)
      if s.mic:
        discard waveInPrepareHeader(d.h, hd, n)
        discard waveInAddBuffer(d.h, hd, n)
      else:
        discard waveOutPrepareHeader(d.h, hd, n)
        discard waveOutWrite(d.h, hd, n)          # (silence first: the latency)
    if s.mic: discard waveInStart(d.h)
    sh.done = not s.mic
    s.thread = cast[ptr Thread[ptr Shared]](allocShared0(sizeof(Thread[ptr Shared])))
    if not startThread(s.thread[], waveLoop, sh):
      deallocShared(s.thread)
      s.thread = nil
      closeDevice(s)
      s.error = "The system gives the sound no thread now."
      return
    s.device = if s.mic: "wavein" else: "waveout"

elif defined(macosx) or defined(ios):
  import native
  type
    AsbD = object
      mSampleRate: float64
      mFormatID, mFormatFlags, mBytesPerPacket, mFramesPerPacket,
        mBytesPerFrame, mChannelsPerFrame, mBitsPerChannel, mReserved: uint32
    AqBuffer = object
      mAudioDataBytesCapacity: uint32
      mAudioData: pointer
      mAudioDataByteSize: uint32
      mUserData: pointer
      mPacketDescriptionCapacity: uint32
      mPacketDescriptions: pointer
      mPacketDescriptionCount: uint32
    AqOut = proc (user, queue: pointer; buf: ptr AqBuffer) {.cdecl, gcsafe, raises: [].}
    AqIn = proc (user, queue: pointer; buf: ptr AqBuffer; at: pointer; packets: uint32; desc: pointer) {.cdecl, gcsafe, raises: [].}
  var
    aqNewOut: proc (f: ptr AsbD; cb: AqOut; user, loop, mode: pointer; flags: uint32; q: ptr pointer): int32 {.cdecl, gcsafe, raises: [].}
    aqNewIn: proc (f: ptr AsbD; cb: AqIn; user, loop, mode: pointer; flags: uint32; q: ptr pointer): int32 {.cdecl, gcsafe, raises: [].}
    aqAlloc: proc (q: pointer; bytes: uint32; buf: ptr ptr AqBuffer): int32 {.cdecl, gcsafe, raises: [].}
    aqEnqueue: proc (q: pointer; buf: ptr AqBuffer; n: uint32; d: pointer): int32 {.cdecl, gcsafe, raises: [].}
    aqStart: proc (q, t: pointer): int32 {.cdecl, gcsafe, raises: [].}
    aqDispose: proc (q: pointer; now: uint8): int32 {.cdecl, gcsafe, raises: [].}
    aqHere = 0

  proc aqLoad(): bool =
    if aqHere == 0:
      aqHere = -1
      let lib = loadLib("/System/Library/Frameworks/AudioToolbox.framework/AudioToolbox")
      if lib != nil:
        aqNewOut = cast[typeof(aqNewOut)](lib.symAddr("AudioQueueNewOutput"))
        aqNewIn = cast[typeof(aqNewIn)](lib.symAddr("AudioQueueNewInput"))
        aqAlloc = cast[typeof(aqAlloc)](lib.symAddr("AudioQueueAllocateBuffer"))
        aqEnqueue = cast[typeof(aqEnqueue)](lib.symAddr("AudioQueueEnqueueBuffer"))
        aqStart = cast[typeof(aqStart)](lib.symAddr("AudioQueueStart"))
        aqDispose = cast[typeof(aqDispose)](lib.symAddr("AudioQueueDispose"))
        if aqNewOut != nil and aqNewIn != nil and aqAlloc != nil and aqEnqueue != nil and aqStart != nil and aqDispose != nil:
          aqHere = 1
    aqHere == 1

  {.push stackTrace: off.}
  proc aqWants(user, queue: pointer; buf: ptr AqBuffer) {.cdecl, gcsafe, raises: [].} =
    let s = cast[ptr Shared](user)
    if s.stop.on: return
    ringTake(s, cast[ptr UncheckedArray[int16]](buf.mAudioData), s.piece)
    buf.mAudioDataByteSize = uint32(s.piece * s.channels * 2)
    {.cast(gcsafe).}: discard aqEnqueue(queue, buf, 0, nil)

  proc aqGives(user, queue: pointer; buf: ptr AqBuffer; at: pointer; packets: uint32; desc: pointer) {.cdecl, gcsafe, raises: [].} =
    let s = cast[ptr Shared](user)
    if s.stop.on: return
    ringPut(s, cast[ptr UncheckedArray[int16]](buf.mAudioData), int(buf.mAudioDataByteSize) div (2 * s.channels))
    {.cast(gcsafe).}: discard aqEnqueue(queue, buf, 0, nil)
  {.pop.}

  proc openDevice(s: SoundStream) =
    if not aqLoad():
      s.error = NotHere
      return
    when defined(ios):
      # (the microphone and the speaker at once; `call`: the phone's own taking out of the echo)
      autoreleasePool:
        let ses = objcSend(ObjcId, objcClass("AVAudioSession"), "sharedInstance")
        if s.mic or s.call:
          discard objcSend(bool, ses, "setCategory:error:", nsString("AVAudioSessionCategoryPlayAndRecord"), pointer(nil))
          if s.call: discard objcSend(bool, ses, "setMode:error:", nsString("AVAudioSessionModeVideoChat"), pointer(nil))
        discard objcSend(bool, ses, "setActive:error:", true, pointer(nil))
    let sh = s.sh
    var f = AsbD(mSampleRate: s.rate.float64, mFormatID: 0x6c70636d'u32, mFormatFlags: 4 or 8,     # 'lpcm', signed, packed
                 mBytesPerPacket: uint32(s.channels * 2), mFramesPerPacket: 1, mBytesPerFrame: uint32(s.channels * 2),
                 mChannelsPerFrame: uint32(s.channels), mBitsPerChannel: 16)
    var q: pointer
    if (if s.mic: aqNewIn(addr f, aqGives, sh, nil, nil, 0, addr q)
        else: aqNewOut(addr f, aqWants, sh, nil, nil, 0, addr q)) != 0 or q == nil:
      s.error = NotHere
      return
    sh.dev = q
    for k in 0 .. 2:
      var b: ptr AqBuffer
      if aqAlloc(q, uint32(sh.piece * sh.channels * 2), addr b) != 0 or b == nil: continue
      if s.mic: discard aqEnqueue(q, b, 0, nil)
      else: aqWants(sh, q, b)
    if aqStart(q, nil) != 0:
      sh.stop.put true
      discard aqDispose(q, 1)
      sh.dev = nil
      s.error = NotHere
      return
    s.device = "audioqueue"

  proc closeDevice(s: SoundStream) =
    s.sh.stop.put true
    if s.sh.dev != nil: discard aqDispose(s.sh.dev, 1)      # (at once: none of its callbacks runs after it)
    s.sh.dev = nil

elif androidApp:
  type AaCallback = proc (stream, user: pointer; data: pointer; frames: int32): int32 {.cdecl, gcsafe, raises: [].}
  type AaError = proc (stream, user: pointer; err: int32) {.cdecl, gcsafe, raises: [].}
  var
    aaBuilder: proc (b: ptr pointer): int32 {.cdecl, gcsafe, raises: [].}
    aaSet: array[10, proc (b: pointer; v: int32) {.cdecl, gcsafe, raises: [].}]
    aaData: proc (b: pointer; cb: AaCallback; user: pointer) {.cdecl, gcsafe, raises: [].}
    aaFail: proc (b: pointer; cb: AaError; user: pointer) {.cdecl, gcsafe, raises: [].}
    aaOpen: proc (b: pointer; s: ptr pointer): int32 {.cdecl, gcsafe, raises: [].}
    aaDelete, aaStart, aaStop, aaClose, aaBurst: proc (x: pointer): int32 {.cdecl, gcsafe, raises: [].}
    aaSize: proc (s: pointer; frames: int32): int32 {.cdecl, gcsafe, raises: [].}
    aaHere = 0
  const aaNames = ["Direction", "SharingMode", "PerformanceMode", "SampleRate", "ChannelCount", "Format", "FramesPerDataCallback",
                   "Usage", "ContentType", "InputPreset"]          # (the last three: Android 9 on)

  proc aaLoad(): bool =
    if aaHere == 0:
      aaHere = -1
      let lib = loadLib("libaaudio.so")          # (Android 8 on)
      if lib != nil:
        aaBuilder = cast[typeof(aaBuilder)](lib.symAddr("AAudio_createStreamBuilder"))
        for i, n in aaNames: aaSet[i] = cast[typeof(aaSet[0])](lib.symAddr(cstring("AAudioStreamBuilder_set" & n)))
        aaData = cast[typeof(aaData)](lib.symAddr("AAudioStreamBuilder_setDataCallback"))
        aaFail = cast[typeof(aaFail)](lib.symAddr("AAudioStreamBuilder_setErrorCallback"))
        aaOpen = cast[typeof(aaOpen)](lib.symAddr("AAudioStreamBuilder_openStream"))
        aaDelete = cast[typeof(aaDelete)](lib.symAddr("AAudioStreamBuilder_delete"))
        aaStart = cast[typeof(aaStart)](lib.symAddr("AAudioStream_requestStart"))
        aaStop = cast[typeof(aaStop)](lib.symAddr("AAudioStream_requestStop"))
        aaClose = cast[typeof(aaClose)](lib.symAddr("AAudioStream_close"))
        aaBurst = cast[typeof(aaBurst)](lib.symAddr("AAudioStream_getFramesPerBurst"))
        aaSize = cast[typeof(aaSize)](lib.symAddr("AAudioStream_setBufferSizeInFrames"))
        if aaBuilder != nil and aaData != nil and aaFail != nil and aaOpen != nil and aaDelete != nil and aaStart != nil and
           aaStop != nil and aaClose != nil: aaHere = 1
    aaHere == 1

  {.push stackTrace: off.}
  proc aaWants(stream, user: pointer; data: pointer; frames: int32): int32 {.cdecl, gcsafe, raises: [].} =
    let s = cast[ptr Shared](user)
    if s.stop.on: return 1
    ringTake(s, cast[ptr UncheckedArray[int16]](data), int(frames))
  proc aaGives(stream, user: pointer; data: pointer; frames: int32): int32 {.cdecl, gcsafe, raises: [].} =
    let s = cast[ptr Shared](user)
    if s.stop.on: return 1
    ringPut(s, cast[ptr UncheckedArray[int16]](data), int(frames))
  proc aaGone(stream, user: pointer; err: int32) {.cdecl, gcsafe, raises: [].} =
    # (headphones put in or pulled out: opened again by the app's side, never here)
    cast[ptr Shared](user).dead.put true
  {.pop.}

  proc openDevice(s: SoundStream) =
    if not aaLoad():
      s.error = "Sound streams need Android 8."
      return
    var b: pointer
    if aaBuilder(addr b) != 0 or b == nil:
      s.error = NotHere
      return
    template opt(i, v: int) =
      if aaSet[i] != nil: aaSet[i](b, int32(v))
    opt 0, (if s.mic: 1 else: 0)
    opt 1, 1                                   # shared
    opt 2, 12                                  # low latency
    opt 3, s.rate
    opt 4, s.channels
    opt 5, 1                                   # 16 bits
    if s.call:
      # (the phone's own taking out of the echo and the noise, and the call's volume)
      if s.mic: opt(9, 7)
      else:
        opt 7, 2
        opt 8, 1
    if s.mic: aaData(b, aaGives, s.sh) else: aaData(b, aaWants, s.sh)
    aaFail(b, aaGone, s.sh)
    var st: pointer
    let r = aaOpen(b, addr st)
    discard aaDelete(b)
    if r != 0 or st == nil:
      s.error = NotHere
      return
    s.sh.dev = st
    if not s.mic and aaBurst != nil and aaSize != nil: discard aaSize(st, 2 * max(1, aaBurst(st)))
    if aaStart(st) != 0:
      discard aaClose(st)
      s.sh.dev = nil
      s.error = NotHere
      return
    s.device = "aaudio"

  proc closeDevice(s: SoundStream) =
    s.sh.stop.put true
    if s.sh.dev != nil:
      discard aaStop(s.sh.dev)
      discard aaClose(s.sh.dev)               # (waits for a callback that runs)
    s.sh.dev = nil

elif defined(linux) or defined(bsd):
  type
    PaSampleSpec {.bycopy.} = object
      format: cint
      rate: uint32
      channels: uint8
    PaBufferAttr {.bycopy.} = object
      maxlength, tlength, prebuf, minreq, fragsize: uint32
  var
    paNew: proc (server, name: cstring; dir: cint; dev, stream: cstring; ss: ptr PaSampleSpec; map: pointer;
                 attr: ptr PaBufferAttr; err: ptr cint): pointer {.cdecl, gcsafe, raises: [].}
    paRead, paWrite: proc (s, data: pointer; n: csize_t; err: ptr cint): cint {.cdecl, gcsafe, raises: [].}
    paFree: proc (s: pointer) {.cdecl, gcsafe, raises: [].}
    sndOpen: proc (pcm: ptr pointer; name: cstring; stream, mode: cint): cint {.cdecl, gcsafe, raises: [].}
    sndSet: proc (pcm: pointer; format, access: cint; channels, rate: cuint; resample: cint; latency: cuint): cint {.cdecl, gcsafe, raises: [].}
    sndRead, sndWrite: proc (pcm, buf: pointer; frames: culong): clong {.cdecl, gcsafe, raises: [].}
    sndRecover: proc (pcm: pointer; err, silent: cint): cint {.cdecl, gcsafe, raises: [].}
    sndClose: proc (pcm: pointer): cint {.cdecl, gcsafe, raises: [].}
    libsAsked = false

  proc noWords(file: cstring; line: cint; fn: cstring; err: cint; fmt: cstring) {.cdecl, varargs.} = discard

  proc loadLibs() =
    if libsAsked: return
    libsAsked = true
    let pa = loadLib("libpulse-simple.so.0")
    if pa != nil:
      paNew = cast[typeof(paNew)](pa.symAddr("pa_simple_new"))
      paRead = cast[typeof(paRead)](pa.symAddr("pa_simple_read"))
      paWrite = cast[typeof(paWrite)](pa.symAddr("pa_simple_write"))
      paFree = cast[typeof(paFree)](pa.symAddr("pa_simple_free"))
    let al = loadLib("libasound.so.2")
    if al != nil:
      sndOpen = cast[typeof(sndOpen)](al.symAddr("snd_pcm_open"))
      sndSet = cast[typeof(sndSet)](al.symAddr("snd_pcm_set_params"))
      sndRead = cast[typeof(sndRead)](al.symAddr("snd_pcm_readi"))
      sndWrite = cast[typeof(sndWrite)](al.symAddr("snd_pcm_writei"))
      sndRecover = cast[typeof(sndRecover)](al.symAddr("snd_pcm_recover"))
      sndClose = cast[typeof(sndClose)](al.symAddr("snd_pcm_close"))
      let quiet = cast[proc (h: pointer): cint {.cdecl.}](al.symAddr("snd_lib_error_set_handler"))
      if quiet != nil: discard quiet(cast[pointer](noWords))

  proc pulseIn(s: ptr Shared) {.thread.} =
    let n = s.piece * s.channels
    let p = cast[ptr UncheckedArray[int16]](allocShared0(n * 2))
    var err: cint
    {.cast(gcsafe).}:
      while not s.stop.on:
        if paRead(s.dev, p, csize_t(n * 2), addr err) < 0:
          s.dead.put true
          break
        ringPut(s, p, s.piece)
    deallocShared(p)
    s.done.put true

  proc pulseOut(s: ptr Shared) {.thread.} =
    let n = s.piece * s.channels
    let p = cast[ptr UncheckedArray[int16]](allocShared0(n * 2))
    var err: cint
    {.cast(gcsafe).}:
      while not s.stop.on:
        ringTake(s, p, s.piece)
        if paWrite(s.dev, p, csize_t(n * 2), addr err) < 0:
          s.dead.put true
          break
    deallocShared(p)
    s.done.put true

  proc alsaIn(s: ptr Shared) {.thread.} =
    let p = cast[ptr UncheckedArray[int16]](allocShared0(s.piece * s.channels * 2))
    {.cast(gcsafe).}:
      var bad = 0
      while not s.stop.on and bad < 50:
        let n = sndRead(s.dev, p, culong(s.piece))
        if n < 0:
          inc bad
          if sndRecover == nil or sndRecover(s.dev, cint(n), 1) < 0: break
        else:
          bad = 0
          if n > 0: ringPut(s, p, int(n))
      if not s.stop.on: s.dead.put true
    deallocShared(p)
    s.done.put true

  proc alsaOut(s: ptr Shared) {.thread.} =
    let p = cast[ptr UncheckedArray[int16]](allocShared0(s.piece * s.channels * 2))
    {.cast(gcsafe).}:
      var bad = 0
      while not s.stop.on and bad < 50:
        ringTake(s, p, s.piece)
        var at = 0
        while at < s.piece and not s.stop.on:
          let n = sndWrite(s.dev, addr p[at * s.channels], culong(s.piece - at))
          if n < 0:
            inc bad
            if bad >= 50 or sndRecover == nil or sndRecover(s.dev, cint(n), 1) < 0:
              bad = 50
              break
          else:
            bad = 0
            at += int(n)
      if not s.stop.on: s.dead.put true
    deallocShared(p)
    s.done.put true

  proc closeDevice(s: SoundStream) =
    s.sh.stop.put true
    if s.thread != nil:
      joinThread(s.thread[])
      deallocShared(s.thread)
      s.thread = nil
    if s.sh.dev != nil:
      if s.device == "pulse": paFree(s.sh.dev) else: discard sndClose(s.sh.dev)
      s.sh.dev = nil

  proc openDevice(s: SoundStream) =
    loadLibs()
    let sh = s.sh
    if paNew != nil and paRead != nil and paWrite != nil and paFree != nil and getEnv("RETRO_SOUND_STREAM") != "alsa":
      var ss = PaSampleSpec(format: 3, rate: uint32(s.rate), channels: uint8(s.channels))      # S16LE
      let bytes = uint32(sh.piece * sh.channels * 2)
      const any = high(uint32)
      var at = PaBufferAttr(maxlength: any, prebuf: any, minreq: any, fragsize: bytes,
                            tlength: uint32(s.rate * s.channels * 2 * s.latencyMs div 1000))
      var err: cint
      sh.dev = paNew(nil, "retro", (if s.mic: 2 else: 1), nil, (if s.call: cstring("call") else: cstring("sound")), addr ss, nil,
                     addr at, addr err)
      if sh.dev != nil:
        s.device = "pulse"
    if sh.dev == nil and sndOpen != nil and sndSet != nil and sndRead != nil and sndWrite != nil and sndClose != nil:
      let name = getEnv("RETRO_ALSA_DEVICE", "default")
      if sndOpen(addr sh.dev, cstring(name), (if s.mic: 1 else: 0), 0) < 0: sh.dev = nil
      elif sndSet(sh.dev, 2, 3, cuint(s.channels), cuint(s.rate), 1, cuint(max(s.latencyMs, 20) * 1000)) < 0:   # (S16_LE, rw)
        discard sndClose(sh.dev)
        sh.dev = nil
      else:
        s.device = "alsa"
    if sh.dev == nil:
      s.error = NotHere
      return
    let work = if s.device == "pulse": (if s.mic: pulseIn else: pulseOut)
               elif s.mic: alsaIn
               else: alsaOut
    s.thread = cast[ptr Thread[ptr Shared]](allocShared0(sizeof(Thread[ptr Shared])))
    if not startThread(s.thread[], work, sh):
      deallocShared(s.thread)
      s.thread = nil
      closeDevice(s)
      s.error = "The system gives the sound no thread now."

else:
  proc openDevice(s: SoundStream) = s.error = NotHere
  proc closeDevice(s: SoundStream) = discard

# ---- the same everywhere -----------------------------------------------------------------------------------

proc now(): int64 = getMonoTime().ticks div 1_000_000

# ---- as the program ends: no callback and no thread of a stream in code whose memory goes
# (Android's recorder went on calling while the C libraries were taken down, and an app that ended with the microphone open
# ended by a fault)
var running: array[32, ptr Shared]
var endsToo = false

proc endStreams() {.noconv.} =
  for slot in running.mitems:
    let sh = atomicExchangeN(addr slot, nil, ATOMIC_ACQ_REL)
    if sh == nil: continue
    sh.stop.put true
    let dev = sh.dev
    when androidApp:
      if dev != nil:
        discard aaStop(dev)
        discard aaClose(dev)
    elif defined(macosx) or defined(ios):
      if dev != nil: discard aqDispose(dev, 1)
    elif compileOption("threads") and not defined(wasm):
      # (its thread ends after the piece it is at)
      for _ in 1 .. 60:
        if dev == nil or sh.done.on: break
        sleep(1)

proc runs(sh: ptr Shared; on: bool) =
  if on and not endsToo:
    endsToo = true
    addExitProc(endStreams)
  for slot in running.mitems:
    var was = if on: nil else: sh
    if atomicCompareExchangeN(addr slot, addr was, (if on: sh else: nil), false, ATOMIC_ACQ_REL, ATOMIC_ACQUIRE): return

# (set by `openMicrophone` alone: an app with speakers only carries nothing that asks for a microphone, and `retroapk`
# declares none for it)
var
  micAllowed: proc (): PersonalAllowed {.nimcall.}
  micAsk: proc () {.nimcall.}

proc begin(s: SoundStream) =
  ## (the device opened -- or, until the user has let the app listen, asked for)
  s.waiting = false
  s.askedAt = now()
  if s.mic:
    case micAllowed()
    of paNo:
      s.error = "The app may not listen: the microphone is off for it in the system's settings."
      return
    of paAsk:
      when not defined(wasm):
        micAsk()
        s.waiting = true
        return
    else: discard
  s.opened = true
  openDevice(s)
  if s.error.len > 0: s.opened = false
  else: runs(s.sh, true)

proc newStream(mic: bool; rate, channels, latencyMs, keepMs: int; call: bool): SoundStream =
  let rate = when defined(wasm): (if mic: rate else: OutRate) else: clamp(rate, 8000, 192000)
  let ch = clamp(channels, 1, 2)
  result = SoundStream(rate: rate, channels: ch, mic: mic, call: call, latencyMs: clamp(latencyMs, 5, 2000))
  let sh = cast[ptr Shared](allocShared0(sizeof(Shared)))
  sh.channels = ch
  sh.piece = clamp(rate * min(result.latencyMs, 40) div 2000, 64, 8192)
  sh.cap = nextPowerOfTwo(max(4 * sh.piece, rate * clamp(keepMs, 20, 60_000) div 1000))
  sh.data = cast[ptr UncheckedArray[int16]](allocShared0(sh.cap * ch * 2))
  result.sh = sh
  begin(result)

proc openMicrophone*(rate = 48000; channels = 1; latencyMs = 20; keepMs = 1000; call = false): SoundStream =
  ## The microphone, listened to from now on: `read` gives what came. `rate`: samples a second, `channels`: 1 or 2 -- the system
  ## makes them of what the microphone gives. `latencyMs`: how long it may gather sound before it hands it on;
  ## `keepMs`: how much is kept for a reader that is late -- what is older is let go of (`lost`). `call`: for a call --
  ## the phone's own taking out of the echo (Android 9 on, iOS). Look at `error`; `waiting`: the user is being asked.
  micAllowed = microphoneAllowed
  micAsk = askMicrophone
  newStream(true, rate, channels, latencyMs, keepMs, call)

proc openSpeaker*(rate = 48000; channels = 1; latencyMs = 40; keepMs = 1000; call = false): SoundStream =
  ## The speakers, playing what `write` gives them from now on, silence while there is nothing. `latencyMs`: how far ahead the
  ## device is given sound (short: soon heard, and a hole when the app is late); `keepMs`: how much `write` takes before
  ## it is heard. `call`: as a call's sound (the phone's call volume, its echo taken out). On a web page the rate is the
  ## page's mixer's: look at `rate`.
  newStream(false, rate, channels, latencyMs, keepMs, call)

proc close*(s: SoundStream) =
  ## Ends the stream: the microphone off, what the speakers were not given yet not heard. Again: nothing.
  if s == nil or s.sh == nil: return
  runs(s.sh, false)
  if s.opened: closeDevice(s)
  s.opened = false
  deallocShared(s.sh.data)
  deallocShared(s.sh)
  s.sh = nil

proc again(s: SoundStream) =
  ## (asked and answered meanwhile, or the device went -- headphones pulled out --: opened again, twice a second at most)
  when defined(wasm):
    if s.mic and s.opened:
      pullMic(s)
      if s.waiting: return
  if s.opened and not s.sh.dead.on or s.error.len > 0 and not s.waiting and not s.sh.dead.on: return
  if now() - s.askedAt < 500: return
  if s.waiting:
    s.askedAt = now()
    if micAllowed() != paAsk: begin(s)
  elif s.sh.dead.on:
    runs(s.sh, false)
    if s.opened: closeDevice(s)
    s.sh.dead.put false
    s.sh.stop.put false
    s.error = ""
    begin(s)
    if s.error.len > 0: s.sh.dead.put true      # (none there now: looked for again)

proc ready*(s: SoundStream): bool =
  ## Sound is coming or going.
  if s == nil or s.sh == nil: return false
  again(s)
  s.opened and not s.waiting and s.error.len == 0

proc available*(s: SoundStream): int =
  ## Microphone: the frames that can be read now. Speakers: the frames `write` would take now.
  if s == nil or s.sh == nil: return 0
  when defined(wasm):
    if s.mic: again(s)
  if s.mic: clamp(s.sh.w.rd - s.sh.r, 0, s.sh.cap)
  else: s.sh.cap - max(0, s.sh.w - s.sh.r.rd)

proc queued*(s: SoundStream): int =
  ## Speakers: the frames written and not heard yet (but for what the device has already).
  if s == nil or s.sh == nil or s.mic: 0 else: max(0, s.sh.w - s.sh.r.rd)

proc frames*(s: SoundStream): int64 =
  ## How many frames the device has given or taken since it was opened: a clock for the pictures that go with the sound.
  if s == nil or s.sh == nil: 0'i64 else: int64(s.sh.took)

proc lost*(s: SoundStream): int64 =
  ## Microphone: frames that came and were not read in time. Speakers: frames of silence put in where no sound had been written.
  if s == nil or s.sh == nil: 0'i64 else: int64(s.sh.lost)

proc level*(s: SoundStream): float =
  ## How loud the last piece was, 0 .. 1 (a meter's).
  if s == nil or s.sh == nil: 0.0 else: float(s.sh.level) / 32767

proc read*(s: SoundStream; into: var openArray[int16]): int =
  ## The microphone's next samples into `into` (its channels one beside the other); how many frames: 0 when a full `into` is
  ## not there yet -- ask again -- or there is no sound.
  if s == nil or s.sh == nil or not s.mic: return 0
  again(s)
  let sh = s.sh
  let n = min(into.len div sh.channels, sh.cap div 2)
  if n <= 0: return 0
  for turn in 0 .. 3:
    let w = sh.claim.rd
    if w - sh.r > sh.cap:
      # (not read in time: on from what is still there, well away from where the device writes)
      let to = w - sh.cap + sh.cap div 4
      sh.lost += to - sh.r
      sh.r = to
    if sh.w.rd - sh.r < n: return 0
    for f in 0 ..< n:
      let at = (sh.r + f) and (sh.cap - 1)
      for c in 0 ..< sh.channels: into[f * sh.channels + c] = sh.data[at * sh.channels + c]
    atomicThreadFence(ATOMIC_SEQ_CST)
    if sh.claim.rd - sh.r <= sh.cap:      # (else written over as it was read: again)
      sh.r += n
      return n

proc read*(s: SoundStream; into: var openArray[float32]): int =
  ## The same as numbers from -1 to 1.
  if s == nil or s.sh == nil or not s.mic: return 0
  var piece: array[2048, int16]
  let most = piece.len div s.channels
  let want = into.len div s.channels
  if s.available < want: 
    again(s)
    return 0
  while result < want:
    let n = s.read(toOpenArray(piece, 0, min(most, want - result) * s.channels - 1))
    if n == 0: return
    for i in 0 ..< n * s.channels: into[result * s.channels + i] = float32(piece[i]) / 32768
    result += n

proc write*(s: SoundStream; samples: openArray[int16]): int =
  ## Gives the speakers `samples` (the channels one beside the other); how many frames they took -- fewer than there are when it
  ## already has as much as it keeps (`available`).
  if s == nil or s.sh == nil or s.mic: return 0
  again(s)
  let sh = s.sh
  result = min(samples.len div sh.channels, s.available)
  let w = sh.w
  for f in 0 ..< result:
    let at = (w + f) and (sh.cap - 1)
    for c in 0 ..< sh.channels: sh.data[at * sh.channels + c] = samples[f * sh.channels + c]
  sh.w.wr w + result

proc write*(s: SoundStream; samples: openArray[float32]): int =
  ## The same from numbers between -1 and 1 (louder ones cut).
  if s == nil or s.sh == nil or s.mic: return 0
  var piece: array[2048, int16]
  let n = min(samples.len div s.channels, s.available)
  while result < n:
    let k = min(piece.len div s.channels, n - result)
    for i in 0 ..< k * s.channels:
      let x = samples[result * s.channels + i]
      piece[i] = int16(clamp((if x != x: 0'f32 else: x) * 32767, -32768, 32767))
    let took = s.write(toOpenArray(piece, 0, k * s.channels - 1))
    if took == 0: return
    result += took

proc clear*(s: SoundStream) =
  ## Microphone: what is waiting let go of. (Speakers: `close`, and open again.)
  if s != nil and s.sh != nil and s.mic: s.sh.r = s.sh.w.rd

when not defined(wasm):
  proc waitFor*(s: SoundStream; frames: int; ms = 1000): bool =
    ## For a thread of the app's own: waits until `available` is `frames` or more, `ms` milliseconds at most; false when not.
    ## (Never in a frame: it would stand still.)
    let until = now() + ms
    while s != nil and s.sh != nil:
      if s.available >= frames: return true
      if now() >= until: return false
      again(s)
      when compileOption("threads"): sleep(2)
      else: return false
