## The GPU renderer drawing a window with Direct3D (0.99.6): the frame drawn into the window's own
## swapchain -- turned the right way up -- read back from the screen where the window is (GDI's
## screen, what the compositor shows), then a part of it changed. Windows (and Wine): $RETRO_TEST_GPU_API
## d3d11 or d3d12 (d3d11 by default); skipped elsewhere.

when not defined(windows):
  echo "test_gpuwindow: skipped (Windows' Direct3D)"
else:
  import std/[os, strutils]
  import retroui, retroui/gpubackend
  import retroui/uirelays/screen
  import retroui/uirelays/drivers/winimport

  type
    WPoint = object
      x, y: int32
    BitmapHead = object
      size: uint32
      width, height: int32
      planes, bitCount: uint16
      compression, sizeImage: uint32
      xPels, yPels: int32
      used, important: uint32

  proc GetDC(h: pointer): pointer {.stdcall, winapi: "user32", importc.}
  proc ReleaseDC(h, dc: pointer): int32 {.stdcall, winapi: "user32", importc.}
  proc ClientToScreen(h: pointer; p: ptr WPoint): int32 {.stdcall, winapi: "user32", importc.}
  proc CreateCompatibleDC(dc: pointer): pointer {.stdcall, winapi: "gdi32", importc.}
  proc CreateCompatibleBitmap(dc: pointer; w, h: int32): pointer {.stdcall, winapi: "gdi32", importc.}
  proc SelectObject(dc, o: pointer): pointer {.stdcall, winapi: "gdi32", importc.}
  proc BitBlt(dst: pointer; x, y, w, h: int32; src: pointer; sx, sy: int32; rop: uint32): int32
    {.stdcall, winapi: "gdi32", importc.}
  proc GetDIBits(dc, bmp: pointer; start, lines: uint32; bits: pointer; bi: ptr BitmapHead; usage: uint32): int32
    {.stdcall, winapi: "gdi32", importc.}
  proc DeleteObject(o: pointer): int32 {.stdcall, winapi: "gdi32", importc.}
  proc DeleteDC(dc: pointer): int32 {.stdcall, winapi: "gdi32", importc.}

  let api = if getEnv("RETRO_TEST_GPU_API").toLowerAscii == "d3d12": gaD3D12 else: gaD3D11
  putEnv("RETRO_GPU", "1")               # (WARP counts here: it is what a CI's machine has)
  setGpuApis([api])

  proc grab(w, h: int): seq[uint32] =
    ## (the window's client area as the screen shows it, its top row first: 0x00RRGGBB)
    sleep(200)
    let hwnd = windowRelays.nativeWindow().b
    var p = WPoint()
    discard ClientToScreen(hwnd, addr p)
    let screen = GetDC(nil)
    let mem = CreateCompatibleDC(screen)
    let bmp = CreateCompatibleBitmap(screen, int32(w), int32(h))
    let old = SelectObject(mem, bmp)
    discard BitBlt(mem, 0, 0, int32(w), int32(h), screen, p.x, p.y, 0x00CC0020'u32 or 0x40000000'u32)
    discard SelectObject(mem, old)
    var bi = BitmapHead(size: uint32(sizeof(BitmapHead)), width: int32(w), height: -int32(h), planes: 1,
                        bitCount: 32)
    result = newSeq[uint32](w * h)
    discard GetDIBits(mem, bmp, 0, uint32(h), addr result[0], addr bi, 0)
    discard DeleteObject(bmp)
    discard DeleteDC(mem)
    discard ReleaseDC(nil, screen)
    for c in result.mitems: c = c and 0xFFFFFF'u32

  var shots: seq[seq[uint32]]
  var frames = 0
  var drawn = false
  var why = ""
  var top = color(40, 120, 200)
  var lw, lh = 0

  app "Direct3D window", 160, 100:
    inc frames
    fill(rect(0, 0, 160, 100), color(250, 250, 250))
    fill(rect(0, 0, 160, 30), top)
    fill(rect(0, 60, 160, 40), color(200, 40, 40))
    if frames == 4:
      drawn = drawnWithGpu() and gpuApi() == api
      why = gpuDescription()
      if not drawn: quitApp()
      let l = windowRelays.getWindowLayout()
      lw = l.width
      lh = l.height
      shots.add grab(lw, lh)
      top = color(20, 200, 60)
      invalidate()
    elif frames == 8:
      shots.add grab(lw, lh)
      quitApp()
    wakeIn(20)

  doAssert drawn, "not drawn by " & $api & ": " & why
  let s = max(1, lw div 160)                # (the screen's scale)
  proc near(c: uint32; r, g, b: int): bool =
    abs(int((c shr 16) and 255) - r) <= 2 and abs(int((c shr 8) and 255) - g) <= 2 and abs(int(c and 255) - b) <= 2
  proc at(i, x, y: int): uint32 = shots[i][y * s * lw + x * s]
  doAssert near(at(0, 20, 10), 40, 120, 200), "the top drawn at the top: " & toHex(at(0, 20, 10))
  doAssert near(at(0, 20, 80), 200, 40, 40), "the foot at the foot: " & toHex(at(0, 20, 80))
  doAssert near(at(0, 20, 45), 250, 250, 250), "the middle: " & toHex(at(0, 20, 45))
  doAssert near(at(1, 20, 10), 20, 200, 60), "the part changed: " & toHex(at(1, 20, 10))
  doAssert near(at(1, 20, 80), 200, 40, 40), "the rest kept"
  echo "test_gpuwindow: ok (", why, ")"
