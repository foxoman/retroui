## Frames shown through Direct3D 11 on Windows (0.99.1, used by `retroui/gpuframes`): the frame
## the CPU drew put in a swapchain's buffer on the GPU -- its changed rows only, the buffer kept
## from frame to frame -- and shown in step with the display.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

when defined(windows):
  import uirelays/drivers/winimport

  type
    Com = ptr object
      vt: ptr UncheckedArray[pointer]
    Guid = object
      d1: uint32
      d2, d3: uint16
      d4: array[8, uint8]
    ModeDesc = object
      w, h, rateNum, rateDen, format, scanline, scaling: uint32
    SwapChainDesc = object
      mode: ModeDesc
      sampleCount, sampleQuality, usage, bufferCount: uint32
      window: pointer
      windowed: int32
      swapEffect, flags: uint32
    Box = object
      left, top, front, right, bottom, back: uint32

  proc D3D11CreateDeviceAndSwapChain(adapter: pointer; driverType: int32; software: pointer;
                                     flags: uint32; levels: pointer; nLevels, sdk: uint32;
                                     desc: ptr SwapChainDesc; swap: ptr Com; dev: ptr Com;
                                     level: ptr uint32; ctx: ptr Com): int32
    {.stdcall, winapi: "d3d11", importc.}

  const
    IidTexture2D = Guid(d1: 0x6f15aaf2'u32, d2: 0xd208, d3: 0x4e89,
                        d4: [0x9a'u8, 0xb4, 0x48, 0x95, 0x35, 0xd3, 0x4f, 0x9c])
    FormatB8G8R8A8 = 87'u32
    UsageRenderTarget = 0x20'u32
    EffectSequential = 1'u32        # (the buffer kept after it is shown: only changed rows sent)

  template call(o: Com; slot: int; T: typedesc): untyped = cast[T](o.vt[slot])

  proc release(o: var Com) =
    if o != nil:
      discard call(o, 2, proc (s: Com): uint32 {.stdcall.})(o)
      o = nil

  var
    swap, dev, ctx, back: Com
    sw, sh: int
    d3dErr = ""
    d3dOn = false
    d3dCount = 0

  proc fail(why: string): bool =
    d3dErr = why
    false

  proc d3d11FramesError*(): string = d3dErr
  proc d3d11FramesOn*(): bool = d3dOn
  proc d3d11FramesShown*(): int = d3dCount

  proc d3d11Frames*(hwnd: pointer; w, h: int): bool =
    ## The window `hwnd` shown through Direct3D 11 from now on; false when it cannot be.
    var desc = SwapChainDesc(mode: ModeDesc(w: uint32(w), h: uint32(h), format: FormatB8G8R8A8),
                             sampleCount: 1, usage: UsageRenderTarget, bufferCount: 1, window: hwnd,
                             windowed: 1, swapEffect: EffectSequential)
    var level = 0'u32
    # (a hardware device, else WARP: Windows' own on the processor)
    for driver in [1'i32, 5'i32]:
      if D3D11CreateDeviceAndSwapChain(nil, driver, nil, 0x20, nil, 0, 7, addr desc, addr swap,
                                       addr dev, addr level, addr ctx) >= 0: break
    if swap == nil: return fail("D3D11CreateDeviceAndSwapChain failed")
    sw = w
    sh = h
    d3dOn = true
    d3dErr = ""
    true

  proc backBuffer(): bool =
    if back != nil: return true
    var iid = IidTexture2D
    call(swap, 9, proc (s: Com; i: uint32; iid: ptr Guid; o: ptr Com): int32 {.stdcall.})(
      swap, 0, addr iid, addr back) >= 0 and back != nil

  proc d3d11FramePresent*(px: ptr UncheckedArray[uint32]; w, h: int; rows: openArray[tuple[y0, y1: int]];
                          whole: bool): bool =
    ## The frame shown: its changed rows into the swapchain's buffer, shown at the next refresh.
    if not d3dOn or w <= 0 or h <= 0: return false
    var all = whole
    if w != sw or h != sh:
      release(back)
      if call(swap, 13, proc (s: Com; n, w, h, f, fl: uint32): int32 {.stdcall.})(
           swap, 0, uint32(w), uint32(h), 0, 0) < 0:
        return fail("ResizeBuffers failed")
      sw = w
      sh = h
      all = true
    if not backBuffer(): return fail("no swapchain buffer")
    let update = call(ctx, 48, proc (c, res: Com; sub: uint32; box: ptr Box; data: pointer;
                                     pitch, depth: uint32) {.stdcall.})
    template put(a, b: int) =
      var bx = Box(left: 0, top: uint32(a), front: 0, right: uint32(w), bottom: uint32(b), back: 1)
      update(ctx, back, 0, addr bx, addr px[a * w], uint32(w * 4), 0)
    if all: put(0, h)
    else:
      for (y0, y1) in rows:
        let a = clamp(y0, 0, h)
        let b = clamp(y1, a, h)
        if b > a: put(a, b)
    let r = call(swap, 8, proc (s: Com; sync, flags: uint32): int32 {.stdcall.})(swap, 1, 0)
    if r < 0: return fail("Present: " & $r)
    inc d3dCount
    true

  proc setD3d11Frames*(on: bool) =
    ## (0.99.37: `d3d11FramesOff()` before) False: Direct3D 11's frames let go of (true: nothing --
    ## they start with the window).
    if on: return
    release(back)
    release(ctx)
    release(swap)
    release(dev)
    d3dOn = false
else:
  proc d3d11FramesError*(): string = "Direct3D is Windows'"
  proc d3d11FramesOn*(): bool = false
  proc d3d11FramesShown*(): int = 0
  proc d3d11Frames*(hwnd: pointer; w, h: int): bool = false
  proc d3d11FramePresent*(px: ptr UncheckedArray[uint32]; w, h: int; rows: openArray[tuple[y0, y1: int]];
                          whole: bool): bool = false
  proc setD3d11Frames*(on: bool) = discard
    ## (0.99.37) Direct3D 11's frames: none off Windows.

proc d3d11FramesOff*() {.deprecated: "setD3d11Frames(false) (0.99.37)".} = setD3d11Frames(false)
  ## (0.99.37) `setD3d11Frames(false)`'s old form, kept for a release.
