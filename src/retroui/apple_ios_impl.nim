## (0.99.12, iOS: included by retroui/apple_ios, which device imports) Picture in picture and drag
## and drop with other apps, as Android has them: `pictureInPicture`, `setAutoPip`, `pipChanged`,
## `inPictureInPicture`, `dragToApps`, `droppedFromApps` there.
##
## Picture in picture (iOS 15 and later): the system's small window shows a layer of sample buffers
## (AVSampleBufferDisplayLayer, behind the app's view) that the app's frames are put into -- its
## picture as drawn, the middle of it of the shape asked for --, AVPictureInPictureController
## holding it; live, no time line. While it shows and the app is in the background the frames go on,
## drawn on the CPU (no GPU work in the background), the GPU's again when the app comes back. The
## app's sound session is playback's (an app with the small window plays on: retroios gives it the
## "audio" background mode).
##
## Drag and drop: the system starts a drag itself, with its long press -- `dragToApps` offers what
## the press lifts (call it as the finger comes down on what may be dragged); what another app
## drops (UIDropInteraction) comes as copies of its files in the app's temporary folder, or text.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[dynlib, locks, os, times]
import native, gfx, core
import uirelays/[input, screen]

type
  CMTime {.bycopy.} = object
    value: int64
    timescale: int32
    flags: uint32
    epoch: int64
  CMTimeRange {.bycopy.} = object
    start, duration: CMTime
  CMSampleTimingInfo {.bycopy.} = object
    duration, presentation, decode: CMTime
  CGSize {.bycopy.} = object
    w, h: float
  CGPoint {.bycopy.} = object
    x, y: float
  CGRect {.bycopy.} = object
    x, y, w, h: float
  OBlockDesc = object
    reserved, size: culong
  OBlock = object
    isa: pointer
    flags, reserved: int32
    invoke: pointer
    descriptor: ptr OBlockDesc

proc objc_allocateClassPair(super: pointer; name: cstring; extra: int): pointer {.importc, cdecl.}
proc objc_registerClassPair(cls: pointer) {.importc, cdecl.}
proc class_addMethod(cls, name, imp: pointer; types: cstring): bool {.importc, cdecl.}
proc class_addProtocol(cls, protocol: pointer): bool {.importc, cdecl.}
proc objc_getProtocol(name: cstring): pointer {.importc, cdecl.}
proc CFRelease(o: pointer) {.importc, cdecl.}
proc CFArrayGetValueAtIndex(a: pointer; i: int): pointer {.importc, cdecl.}
proc CFDictionarySetValue(d, key, value: pointer) {.importc, cdecl.}
var kCFBooleanTrue {.importc.}: pointer
var concreteGlobalBlock {.importc: "_NSConcreteGlobalBlock".}: array[32, pointer]

var
  media: tuple[tried: bool; lib, cv: LibHandle]
  cvCreate: proc (a: pointer; w, h: csize_t; fmt: uint32; attrs: pointer; o: ptr pointer): int32 {.cdecl.}
  cvLock: proc (b: pointer; f: uint64): int32 {.cdecl.}
  cvUnlock: proc (b: pointer; f: uint64): int32 {.cdecl.}
  cvBase: proc (b: pointer): pointer {.cdecl.}
  cvRow: proc (b: pointer): csize_t {.cdecl.}
  cmFormat: proc (a, img: pointer; o: ptr pointer): int32 {.cdecl.}
  cmSample: proc (a, img, fmt: pointer; t: ptr CMSampleTimingInfo; o: ptr pointer): int32 {.cdecl.}
  cmAttach: proc (s: pointer; make: bool): pointer {.cdecl.}
  displayNow, ioSurfaceKey: pointer

proc loadMedia(): bool =
  ## (AVKit, AVFoundation, CoreMedia, CoreVideo: loaded as they are first needed -- an app that never
  ## asks links none of them)
  if media.tried: return cvCreate != nil and cmSample != nil
  media.tried = true
  const fw = "/System/Library/Frameworks/"
  discard loadLib(fw & "AVFoundation.framework/AVFoundation")
  discard loadLib(fw & "AVKit.framework/AVKit")
  media.lib = loadLib(fw & "CoreMedia.framework/CoreMedia")
  media.cv = loadLib(fw & "CoreVideo.framework/CoreVideo")
  if media.lib == nil or media.cv == nil: return false
  cvCreate = cast[typeof(cvCreate)](media.cv.symAddr("CVPixelBufferCreate"))
  cvLock = cast[typeof(cvLock)](media.cv.symAddr("CVPixelBufferLockBaseAddress"))
  cvUnlock = cast[typeof(cvUnlock)](media.cv.symAddr("CVPixelBufferUnlockBaseAddress"))
  cvBase = cast[typeof(cvBase)](media.cv.symAddr("CVPixelBufferGetBaseAddress"))
  cvRow = cast[typeof(cvRow)](media.cv.symAddr("CVPixelBufferGetBytesPerRow"))
  cmFormat = cast[typeof(cmFormat)](media.lib.symAddr("CMVideoFormatDescriptionCreateForImageBuffer"))
  cmSample = cast[typeof(cmSample)](media.lib.symAddr("CMSampleBufferCreateReadyWithImageBuffer"))
  cmAttach = cast[typeof(cmAttach)](media.lib.symAddr("CMSampleBufferGetSampleAttachmentsArray"))
  let k = media.lib.symAddr("kCMSampleAttachmentKey_DisplayImmediately")
  if k != nil: displayNow = cast[ptr pointer](k)[]
  let s = media.cv.symAddr("kCVPixelBufferIOSurfacePropertiesKey")
  if s != nil: ioSurfaceKey = cast[ptr pointer](s)[]
  cvCreate != nil and cvLock != nil and cvUnlock != nil and cvBase != nil and cvRow != nil and cmFormat != nil and
    cmSample != nil and cmAttach != nil and displayNow != nil

proc mainView(): ObjcId =
  let (kind, v, _) = windowRelays.nativeWindow()
  if kind == "uikit": v else: nil

proc newOf(cls: string): ObjcId = objcSend(ObjcId, objcSend(ObjcId, objcClass(cls), "alloc"), "init")

proc callBool(blk: pointer; ok: bool) =
  ## (a completion handler of the system's called: `^(BOOL)`)
  if blk != nil: cast[proc (b: pointer; v: bool) {.cdecl.}](cast[ptr OBlock](blk).invoke)(blk, ok)

proc callVoid(blk: pointer) =
  if blk != nil: cast[proc (b: pointer) {.cdecl.}](cast[ptr OBlock](blk).invoke)(blk)

proc appActive(): bool =
  ## (the app in front: UIApplicationStateActive)
  objcSend(int, objcSend(ObjcId, objcClass("UIApplication"), "sharedApplication"), "applicationState") == 0

# ---- picture in picture ------------------------------------------------------------------------------

var
  pipLayer, pipCtl, pipDelegate: ObjcId
  pipActive, pipWanted, pipAuto, pipCpu: bool
  pipTurns*: int                        ## (into it or out of it: how many times -- `pipChanged`)
  pipAspect = (0, 0)
  pipWantedAt, pipFedAt, pipPausedAt: float
  pipGpuBefore: GpuMode

proc pipStarted(self, cmd, ctl: ObjcId) {.cdecl.} =
  pipActive = true
  pipWanted = false
  inc pipTurns
  ui.redraw = true

proc pipStopped(self, cmd, ctl: ObjcId) {.cdecl.} =
  pipActive = false
  inc pipTurns
  ui.redraw = true
  if not appActive(): ui.paused = true      # (closed from the small window: the app at rest again)

proc pipFailed(self, cmd, ctl, err: ObjcId) {.cdecl.} =
  pipWanted = false

proc pipRestore(self, cmd, ctl: ObjcId; handler: pointer) {.cdecl.} = callBool(handler, true)

proc pipSetPlaying(self, cmd, ctl: ObjcId; playing: bool) {.cdecl.} = discard
  ## (its play button: the app's own picture goes on -- what plays is the app's to say)

proc pipRange(self, cmd, ctl: ObjcId): CMTimeRange {.cdecl.} =
  ## (live: no time line, no skipping)
  CMTimeRange(start: CMTime(flags: 1 or 8), duration: CMTime(flags: 1 or 4))

proc pipPaused(self, cmd, ctl: ObjcId): bool {.cdecl.} = false

proc pipRenderSize(self, cmd, ctl: ObjcId; size: CGSize) {.cdecl.} = discard

proc pipSkip(self, cmd, ctl: ObjcId; by: CMTime; handler: pointer) {.cdecl.} = callVoid(handler)

proc pipDelegateObj(): ObjcId =
  if pipDelegate != nil: return pipDelegate
  var cls = objcClass("RetroPipDelegate")
  if cls == nil:
    cls = objc_allocateClassPair(objcClass("NSObject"), "RetroPipDelegate", 0)
    if cls == nil: return nil
    for p in ["AVPictureInPictureControllerDelegate", "AVPictureInPictureSampleBufferPlaybackDelegate"]:
      let proto = objc_getProtocol(cstring(p))
      if proto != nil: discard class_addProtocol(cls, proto)
    discard class_addMethod(cls, sel("pictureInPictureControllerDidStartPictureInPicture:"),
                            cast[pointer](pipStarted), "v@:@")
    discard class_addMethod(cls, sel("pictureInPictureControllerDidStopPictureInPicture:"),
                            cast[pointer](pipStopped), "v@:@")
    discard class_addMethod(cls, sel("pictureInPictureController:failedToStartPictureInPictureWithError:"),
                            cast[pointer](pipFailed), "v@:@@")
    discard class_addMethod(cls, sel("pictureInPictureController:restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:"),
                            cast[pointer](pipRestore), "v@:@@?")
    discard class_addMethod(cls, sel("pictureInPictureController:setPlaying:"), cast[pointer](pipSetPlaying), "v@:@B")
    discard class_addMethod(cls, sel("pictureInPictureControllerTimeRangeForPlayback:"), cast[pointer](pipRange),
                            "{?={?=qiIq}{?=qiIq}}@:@")
    discard class_addMethod(cls, sel("pictureInPictureControllerIsPlaybackPaused:"), cast[pointer](pipPaused), "B@:@")
    discard class_addMethod(cls, sel("pictureInPictureController:didTransitionToRenderSize:"),
                            cast[pointer](pipRenderSize), "v@:@{CGSize=dd}")
    discard class_addMethod(cls, sel("pictureInPictureController:skipByInterval:completionHandler:"),
                            cast[pointer](pipSkip), "v@:@{?=qiIq}@?")
    objc_registerClassPair(cls)
  pipDelegate = objcSend(ObjcId, objcSend(ObjcId, cls, "alloc"), "init")
  pipDelegate

proc iosPipSupported*(): bool =
  ## Picture in picture can be had: iOS 15 and later, a device with it.
  if not loadMedia(): return false
  let c = objcClass("AVPictureInPictureController")
  c != nil and objcClass("AVPictureInPictureControllerContentSource") != nil and
    objcSend(bool, c, "isPictureInPictureSupported")

proc pipFeed() =
  ## (the app's frame as drawn -- the middle of it of the shape asked for, at most 720 pixels long --
  ## into the layer of the small window)
  let b = framePicture()
  if b == nil or b.w <= 0 or b.h <= 0 or b.px.len < b.w * b.h: return
  var (cx, cy, cw, ch) = (0, 0, b.w, b.h)
  if pipAspect[0] > 0 and pipAspect[1] > 0:
    let want = b.w * pipAspect[1] div pipAspect[0]
    if want <= b.h:
      ch = max(1, want)
      cy = (b.h - ch) div 2
    else:
      cw = max(1, b.h * pipAspect[0] div pipAspect[1])
      cx = (b.w - cw) div 2
  let k = max(1.0, float(max(cw, ch)) / 720)
  let w = max(1, int(float(cw) / k))
  let h = max(1, int(float(ch) / k))
  var attrs: ObjcId = nil
  if ioSurfaceKey != nil:
    attrs = objcSend(ObjcId, objcClass("NSDictionary"), "dictionaryWithObject:forKey:",
                     objcSend(ObjcId, objcClass("NSDictionary"), "dictionary"), ioSurfaceKey)
  var pb: pointer
  if cvCreate(nil, csize_t(w), csize_t(h), 0x42475241'u32, attrs, addr pb) != 0 or pb == nil: return   # 'BGRA'
  if cvLock(pb, 0) == 0:
    let base = cast[ptr UncheckedArray[byte]](cvBase(pb))
    let stride = int(cvRow(pb))
    for y in 0 ..< h:
      let row = cast[ptr UncheckedArray[uint32]](addr base[y * stride])
      let sy = cy + min(ch - 1, int(float(y) * k))
      for x in 0 ..< w:
        row[x] = b.px[sy * b.w + cx + min(cw - 1, int(float(x) * k))] or 0xFF000000'u32   # (B, G, R, A in memory)
    discard cvUnlock(pb, 0)
  var fmt, sample: pointer
  var timing: CMSampleTimingInfo                # (no times: shown at once)
  if cmFormat(nil, pb, addr fmt) == 0 and cmSample(nil, pb, fmt, addr timing, addr sample) == 0 and sample != nil:
    let a = cmAttach(sample, true)
    if a != nil: CFDictionarySetValue(CFArrayGetValueAtIndex(a, 0), displayNow, kCFBooleanTrue)
    if objcSend(int, pipLayer, "status") == 2: objcSend(void, pipLayer, "flush")   # (failed: from the start)
    objcSend(void, pipLayer, "enqueueSampleBuffer:", sample)
    CFRelease(sample)
  if fmt != nil: CFRelease(fmt)
  CFRelease(pb)

proc pipMake(): bool =
  ## (the layer behind the app's view, the controller over it, the sound session playback's)
  if pipCtl != nil: return true
  if not iosPipSupported(): return false
  let view = mainView()
  if view == nil: return false
  autoreleasePool:
    let session = objcSend(ObjcId, objcClass("AVAudioSession"), "sharedInstance")
    if session != nil:
      discard objcSend(bool, session, "setCategory:error:", nsString("AVAudioSessionCategoryPlayback"), nil)
      discard objcSend(bool, session, "setActive:error:", true, nil)
    pipLayer = newOf("AVSampleBufferDisplayLayer")
    if pipLayer == nil: return false
    objcSend(void, pipLayer, "setVideoGravity:", nsString("AVLayerVideoGravityResizeAspect"))
    let r = objcSend(CGRect, view, "bounds")
    objcSend(void, pipLayer, "setFrame:", r)
    # (in the window, under the app's view: there for the system, hidden by the app's drawing)
    let win = objcSend(ObjcId, view, "window")
    let host = if win != nil: objcSend(ObjcId, win, "layer") else: objcSend(ObjcId, view, "layer")
    objcSend(void, host, "insertSublayer:atIndex:", pipLayer, 0'u32)
    let src = objcSend(ObjcId, objcSend(ObjcId, objcClass("AVPictureInPictureControllerContentSource"), "alloc"),
                       "initWithSampleBufferDisplayLayer:playbackDelegate:", pipLayer, pipDelegateObj())
    if src == nil: return false
    pipCtl = objcSend(ObjcId, objcSend(ObjcId, objcClass("AVPictureInPictureController"), "alloc"),
                      "initWithContentSource:", src)
    if pipCtl == nil: return false
    objcSend(void, pipCtl, "setDelegate:", pipDelegateObj())
    if respondsTo(pipCtl, "setRequiresLinearPlayback:"): objcSend(void, pipCtl, "setRequiresLinearPlayback:", true)
  pipFeed()
  true

proc iosPipStart*(aspectW, aspectH: int): bool =
  ## `pictureInPicture` on iOS: asked for -- the small window comes once the system says it can
  ## (a frame or two).
  if pipActive: return true
  pipAspect = (aspectW, aspectH)
  if not pipMake(): return false
  pipWanted = true
  pipWantedAt = epochTime()
  wakeIn(16)
  true

proc iosPipAuto*(on: bool; aspectW, aspectH: int) =
  ## `setAutoPip` on iOS: the small window by itself as the user leaves the app.
  pipAuto = on
  if on: pipAspect = (aspectW, aspectH)
  if (on and pipMake()) or pipCtl != nil:
    if respondsTo(pipCtl, "setCanStartPictureInPictureAutomaticallyFromInline:"):
      objcSend(void, pipCtl, "setCanStartPictureInPictureAutomaticallyFromInline:", on)

proc iosPipOn*(): bool = pipActive
  ## The small window shows now.

proc pipOnPause() {.nimcall.} =
  ## (the app to the background with the small window up, or about to be: its frames go on, on the
  ## CPU)
  if not (pipActive or pipWanted or pipAuto): return
  if drawnWithGpu() and not pipCpu:
    pipGpuBefore = gpuMode()
    pipCpu = true
    setGpuMode(gmCpu)
  pipPausedAt = epochTime()
  ui.paused = false

proc pipFrame() =
  if pipCpu and appActive():
    pipCpu = false
    setGpuMode(pipGpuBefore)               # (the app in front again: the GPU's frames)
  if pipCtl == nil or not (pipActive or pipWanted or pipAuto): return
  let now = epochTime()
  if pipAuto and not (pipActive or pipWanted) and pipPausedAt > 0 and now - pipPausedAt > 2 and not appActive():
    # (left with the small window armed, and it did not come: the app at rest in the background)
    pipPausedAt = 0
    ui.paused = true
    return
  let every = if pipActive or pipWanted: 1.0 / 30 else: 0.5
  if now - pipFedAt >= every or now < pipFedAt:
    pipFedAt = now
    autoreleasePool: pipFeed()
  if pipWanted:
    if objcSend(bool, pipCtl, "isPictureInPicturePossible"):
      pipWanted = false
      objcSend(void, pipCtl, "startPictureInPicture")
    elif now - pipWantedAt > 3: pipWanted = false    # (the system never said it can)
  if pipActive or pipWanted: wakeIn(33)
  elif pipAuto: wakeIn(500)

# ---- drag and drop with other apps -------------------------------------------------------------------

var
  dragLock: Lock
  offer: tuple[paths: seq[string]; text: string; at: float]
  drops: seq[tuple[file: bool; value: string]]
  dropAt: CGPoint
  dropWanted, interactions: bool
  dropDesc = OBlockDesc(size: culong(sizeof(OBlock)))
  fileBlock, textBlock: OBlock
initLock(dragLock)

proc onItems(self, cmd, inter, session: ObjcId): ObjcId {.cdecl.} =
  ## (the system's long press lifted: the items offered while the finger is down, else none)
  var items: seq[ObjcId]
  withLock dragLock:
    if epochTime() - offer.at < 1.5:
      for p in offer.paths:
        let url = objcSend(ObjcId, objcClass("NSURL"), "fileURLWithPath:", nsString(p))
        let prov = objcSend(ObjcId, objcSend(ObjcId, objcClass("NSItemProvider"), "alloc"), "initWithContentsOfURL:", url)
        if prov != nil:
          objcSend(void, prov, "setSuggestedName:", nsString(extractFilename(p)))
          items.add objcSend(ObjcId, objcSend(ObjcId, objcSend(ObjcId, objcClass("UIDragItem"), "alloc"),
                                              "initWithItemProvider:", prov), "autorelease")
          objcSend(void, prov, "release")
      if offer.text.len > 0:
        let prov = objcSend(ObjcId, objcSend(ObjcId, objcClass("NSItemProvider"), "alloc"), "initWithObject:",
                            nsString(offer.text))
        if prov != nil:
          items.add objcSend(ObjcId, objcSend(ObjcId, objcSend(ObjcId, objcClass("UIDragItem"), "alloc"),
                                              "initWithItemProvider:", prov), "autorelease")
          objcSend(void, prov, "release")
      offer.at = 0
  if items.len == 0: objcSend(ObjcId, objcClass("NSArray"), "array")
  else: objcSend(ObjcId, objcClass("NSArray"), "arrayWithObjects:count:", addr items[0], culong(items.len))

proc onCanDrop(self, cmd, inter, session: ObjcId): bool {.cdecl.} = dropWanted
  ## (drops taken once the app asks for them: `droppedFromApps`)

proc onDropUpdate(self, cmd, inter, session: ObjcId): ObjcId {.cdecl.} =
  objcSend(ObjcId, objcSend(ObjcId, objcSend(ObjcId, objcClass("UIDropProposal"), "alloc"), "initWithDropOperation:",
                            culong(2)), "autorelease")         # (UIDropOperationCopy)

proc onFile(b: pointer; url, err: ObjcId) {.cdecl.} =
  ## (a file of the other app's, given for this moment: copied into the app's temporary folder)
  if url == nil: return
  let src = toNim(objcSend(ObjcId, url, "path"))
  let dir = getTempDir() / "dropped"
  try:
    createDir(dir)
    var dst = dir / extractFilename(src)
    var n = 1
    while fileExists(dst):
      let (_, name, ext) = splitFile(src)
      dst = dir / name & " " & $n & ext
      inc n
    copyFile(src, dst)
    withLock dragLock: drops.add (true, dst)
    interruptWaitEvent()
  except OSError, IOError: discard

proc onText(b: pointer; obj, err: ObjcId) {.cdecl.} =
  if obj == nil: return
  let s = toNim(obj)
  withLock dragLock: drops.add (false, s)
  interruptWaitEvent()

proc onDrop(self, cmd, inter, session: ObjcId) {.cdecl.} =
  ## (dropped: each item's file -- or its text -- read as the system gives it, on its own thread)
  let view = mainView()
  if view != nil:
    let p = objcSend(CGPoint, session, "locationInView:", view)
    withLock dragLock: dropAt = p
  let items = objcSend(ObjcId, session, "items")
  let n = objcSend(int, items, "count")
  for i in 0 ..< n:
    let prov = objcSend(ObjcId, objcSend(ObjcId, items, "objectAtIndex:", culong(i)), "itemProvider")
    let isFile = objcSend(bool, prov, "hasItemConformingToTypeIdentifier:", nsString("public.file-url")) or
                 objcSend(bool, prov, "hasItemConformingToTypeIdentifier:", nsString("public.image")) or
                 not objcSend(bool, prov, "canLoadObjectOfClass:", objcClass("NSString"))
    if isFile:
      let types = objcSend(ObjcId, prov, "registeredTypeIdentifiers")
      if objcSend(int, types, "count") > 0:
        discard objcSend(ObjcId, prov, "loadFileRepresentationForTypeIdentifier:completionHandler:",
                         objcSend(ObjcId, types, "objectAtIndex:", culong(0)), addr fileBlock)
    else:
      discard objcSend(ObjcId, prov, "loadObjectOfClass:completionHandler:", objcClass("NSString"), addr textBlock)

proc installInteractions() =
  ## (on the app's view, once: its drags lifted by the system, what other apps drop)
  if interactions: return
  let view = mainView()
  if view == nil or objcClass("UIDragInteraction") == nil: return
  interactions = true
  fileBlock = OBlock(isa: addr concreteGlobalBlock, flags: 1'i32 shl 28, invoke: cast[pointer](onFile),
                     descriptor: addr dropDesc)
  textBlock = OBlock(isa: addr concreteGlobalBlock, flags: 1'i32 shl 28, invoke: cast[pointer](onText),
                     descriptor: addr dropDesc)
  var cls = objcClass("RetroAppDrag")
  if cls == nil:
    cls = objc_allocateClassPair(objcClass("NSObject"), "RetroAppDrag", 0)
    if cls == nil: return
    for p in ["UIDragInteractionDelegate", "UIDropInteractionDelegate"]:
      let proto = objc_getProtocol(cstring(p))
      if proto != nil: discard class_addProtocol(cls, proto)
    discard class_addMethod(cls, sel("dragInteraction:itemsForBeginningSession:"), cast[pointer](onItems), "@@:@@")
    discard class_addMethod(cls, sel("dropInteraction:canHandleSession:"), cast[pointer](onCanDrop), "B@:@@")
    discard class_addMethod(cls, sel("dropInteraction:sessionDidUpdate:"), cast[pointer](onDropUpdate), "@@:@@")
    discard class_addMethod(cls, sel("dropInteraction:performDrop:"), cast[pointer](onDrop), "v@:@@")
    objc_registerClassPair(cls)
  let d = objcSend(ObjcId, objcSend(ObjcId, cls, "alloc"), "init")
  autoreleasePool:
    let drag = objcSend(ObjcId, objcSend(ObjcId, objcClass("UIDragInteraction"), "alloc"), "initWithDelegate:", d)
    objcSend(void, drag, "setEnabled:", true)          # (off on iPhones by default)
    objcSend(void, view, "addInteraction:", drag)
    let drop = objcSend(ObjcId, objcSend(ObjcId, objcClass("UIDropInteraction"), "alloc"), "initWithDelegate:", d)
    objcSend(void, view, "addInteraction:", drop)

proc iosDragOffer*(paths: openArray[string]; text: string): bool =
  ## `dragToApps` on iOS: what the system's long press lifts now -- `paths`, `text` -- while the
  ## finger is down (a second and a half).
  installInteractions()
  if not interactions: return false
  withLock dragLock: offer = (@paths, text, epochTime())
  true

proc iosDropTake*(): tuple[files, texts: seq[string]; x, y: float] =
  ## `droppedFromApps` on iOS: what other apps dropped since it was last asked (where: the view's
  ## pixels).
  dropWanted = true
  installInteractions()
  let view = mainView()
  let k = if view != nil: objcSend(float, view, "contentScaleFactor") else: 1.0
  withLock dragLock:
    for d in drops:
      if d.file: result.files.add d.value else: result.texts.add d.value
    drops.setLen(0)
    result.x = dropAt.x * k
    result.y = dropAt.y * k

proc iosAppFrame() {.nimcall.} =
  ## (each frame: the view's interactions put on it as it comes; the small window fed)
  installInteractions()
  pipFrame()

endFrameHooks.add iosAppFrame
pauseHooks.add pipOnPause
