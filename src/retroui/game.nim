## Games (0.97): a screen of the game's own size made as big as whole pixels allow, a fixed step
## whatever the display, the keys and game controllers held, sprites from a sheet drawn as one
## batch, a camera, tile layers, collisions, particles and sounds -- in the window's frame like
## any other part of an app, with no frame of its own to run.
##
## .. code-block:: nim
##   import retroui, retroui/game
##   let sheet = spriteSheet(loadPicture("hero.png"), 16, 16)    # frames of 16 x 16
##   var hero = Sprite(x: 40, y: 120)
##   app "Runner", 960, 540:
##     gameScreen(320, 180, color(20, 24, 40))   # the game's 320 x 180, whole pixels, bars beside
##     for step in gameSteps():                  # 60 steps a second, whatever the display
##       if held(KeyRight) or pad().right: hero.x += 1.5
##       hero.frame = animFrame(0, 4, fps = 8)  # frames 0..3, eight a second
##     camera.x = hero.x - 160
##     drawSprites(sheet, [hero])
##
## - `gameScreen` takes the window's space below what came before it, fills it with the game's
##   `w` x `h` pixels times the most whole times it holds (crisp pixels; smaller than the game,
##   as big as fits), the rest in bars. Positions are the game's pixels from there on:
##   `drawSprites`, `drawTiles`, `drawParticles`, `gameRect` (for the kit's own drawing over
##   it), `gamePoint` (a click or a finger, in the game). Without it they are the window's.
## - `gameSteps` runs the game's logic a fixed number of times a second -- the same game at 60
##   Hz, 120 Hz, a slow frame -- and asks for the frames; nothing runs while the window is
##   hidden, the app in the background, or `gamePaused`, and no rush of steps comes after.
## - `held(key)`, `pressed(key)`: the keyboard; `pad(i)`: a game controller -- Xbox's,
##   PlayStation's, Switch's, others with the same layout -- on Windows (XInput), macOS and iOS
##   (Game Controller), Linux (evdev: /dev/input), Android and in a browser (its Gamepad API).
## - Sprites of one sheet are one draw for the GPU, one after another; on the CPU each row is
##   mixed in eight pixels at a time (AVX2), four elsewhere. A frame of a game allocates
##   nothing.
## - `playSound`, `makeTone`, `decodeWav` are the kit's own (`retroui/media`), mixed as they
##   are asked: low latency.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[math, monotimes, times]
import core, gfx, motion, media, mediaaudio
import uirelays/[coords, screen, input]
import uirelays/drivers/winimport   # (Windows' functions in the import table: winapi)

export media.playSound, media.stopSound, media.SoundId, mediaaudio.Sound, mediaaudio.makeTone,
       mediaaudio.decodeWav, mediaaudio.Waveform

# ---- the screen of the game --------------------------------------------------------------------

type
  GameView* = object
    ## Where the game's pixels are in the window (`gameScreen`): its top left and how many
    ## logical pixels one of the game's is, the rectangle it fills.
    x*, y*: float
    k*: float
    w*, h*: int
    area*: Rect

var
  view = GameView(k: 1)
  viewFrame = -1                 # (the frame `gameScreen` set `view` in: else the window's)
  camera*: tuple[x, y: float]
    ## The game's point at the screen's top left: sprites, tiles and particles drawn where they
    ## are minus it (not those drawn with `fixed`).

proc viewOn(): bool {.inline.} = viewFrame >= ui.frameNo - 1
  ## (`gameScreen` drew this frame or the last: a click at the top of the block before it is in it)

proc gameView*(): GameView =
  ## The game's screen this frame or the last (`gameScreen`), else the window's own pixels.
  if viewOn(): view else: GameView(k: 1, w: ui.w, h: ui.h,
                                                area: rect(0, 0, ui.w, ui.h))

proc gameScreen*(w, h: int; bg = color(0, 0, 0); bars = color(0, 0, 0); fill = true): Rect {.discardable.} =
  ## The game's screen of `w` x `h` of its pixels, in the space left below what came before it:
  ## as many whole screen pixels to one of the game's as fit (crisp; when it is larger than the
  ## space, as big as fits), in the middle, `bars` beside it, `bg` under the game. `fill` false:
  ## only the game's own rectangle drawn (a background of the app's). Returns that rectangle.
  ## Drawn after it, sprites, tiles and particles are in the game's pixels.
  let area = place(0, remainingH(), fill = true)
  let s = float(max(1, pxScale))
  let dw = float(area.w) * s
  let dh = float(area.h) * s
  var kd = floor(min(dw / float(max(1, w)), dh / float(max(1, h))))
  if kd < 1: kd = min(dw / float(max(1, w)), dh / float(max(1, h)))   # (smaller than the game)
  let gw = float(w) * kd
  let gh = float(h) * kd
  let ox = floor((dw - gw) / 2)
  let oy = floor((dh - gh) / 2)
  view = GameView(x: float(area.x) + ox / s, y: float(area.y) + oy / s, k: kd / s, w: w, h: h)
  view.area = rect(int(floor(view.x)), int(floor(view.y)), int(ceil(gw / s)), int(ceil(gh / s)))
  viewFrame = ui.frameNo
  if fill:
    if bars != bg:
      fill(area, bars)
    fill(view.area, bg)
  view.area

proc gameRect*(x, y, w, h: float; fixed = false): Rect =
  ## The game's rectangle (its pixels; minus the camera unless `fixed`) in the window's logical
  ## pixels: to draw with the kit's own (`fill`, `text`) over the game.
  let v = gameView()
  let cx = if fixed: 0.0 else: camera.x
  let cy = if fixed: 0.0 else: camera.y
  let x0 = v.x + (x - cx) * v.k
  let y0 = v.y + (y - cy) * v.k
  rect(int(round(x0)), int(round(y0)), max(1, int(round(x0 + w * v.k)) - int(round(x0))),
       max(1, int(round(y0 + h * v.k)) - int(round(y0))))

proc gamePoint*(px, py: int; fixed = false): tuple[x, y: float] =
  ## A point of the window (the pointer's: `ui.mx`, `ui.my`) in the game's pixels, plus the
  ## camera unless `fixed`.
  let v = gameView()
  ((float(px) - v.x) / v.k + (if fixed: 0.0 else: camera.x),
   (float(py) - v.y) / v.k + (if fixed: 0.0 else: camera.y))

proc follow*(x, y: float; worldW = 0.0; worldH = 0.0; ease = 1.0) =
  ## The camera moved so the game's point `x`, `y` is in the middle of its screen -- `ease`
  ## of the way there each call (1: at once; 0.1: smooth, called each step) --, kept inside a
  ## world of `worldW` x `worldH` when they are given.
  let v = gameView()
  var tx = x - float(v.w) / 2
  var ty = y - float(v.h) / 2
  if worldW > 0: tx = clamp(tx, 0.0, max(0.0, worldW - float(v.w)))
  if worldH > 0: ty = clamp(ty, 0.0, max(0.0, worldH - float(v.h)))
  camera.x += (tx - camera.x) * clamp(ease, 0.0, 1.0)
  camera.y += (ty - camera.y) * clamp(ease, 0.0, 1.0)

# ---- a fixed step ----------------------------------------------------------------------------------

var
  gamePaused* = false
    ## No steps while true (the frames still drawn): a pause menu.
  gameTicks*: int
    ## How many steps `gameSteps` has run.
  gameMs*: float
    ## The game's own time, milliseconds: steps times their length (stops while paused).
  lastStepFrame = MonoTime()
  stepHz = 60.0

const GameClock = Id(0x6A4D_4531)

iterator gameSteps*(hz = 60.0; maxSteps = 8): int =
  ## The steps of the game's logic this frame, `hz` a second whatever the display's rate: none
  ## while `gamePaused`, the window hidden or the app in the background; after a pause, or a
  ## frame late by more than `maxSteps`, the time lost is dropped, not caught up in a rush.
  ## Yields the step's number this frame (0, 1, ...).
  stepHz = hz
  let now = getMonoTime()
  let gap = if lastStepFrame == MonoTime(): 0'i64 else: (now - lastStepFrame).inMilliseconds
  lastStepFrame = now
  let running = not gamePaused and not ui.hidden and not ui.paused
  if gap > 250: discard fixedStepsAt(GameClock, 1000 / hz, false, maxSteps)   # (back from away)
  let n = fixedStepsAt(GameClock, 1000 / hz, running, maxSteps).n
  for i in 0 ..< n:
    inc gameTicks
    gameMs += 1000 / hz
    yield i

proc stepSeconds*(): float = 1 / stepHz
  ## One step's length in seconds (`gameSteps`' `hz`): speeds per second times it.

proc animFrame*(first, count: int; fps: float; loop = true; startMs = 0.0): int =
  ## The frame of an animation of `count` frames from `first`, `fps` a second, on the game's
  ## own time (`gameMs`: it stops with the game) since `startMs`; not `loop`ing, the last stays.
  if count <= 1: return first
  let n = int(floor(max(0.0, gameMs - startMs) * fps / 1000))
  first + (if loop: n mod count else: min(n, count - 1))

# ---- keys and game controllers ----------------------------------------------------------------------

proc held*(k: KeyCode): bool = k in ui.keysHeld
  ## `k` is down now (pressed, not yet let go): moving while an arrow is held.

proc pressed*(k: KeyCode): bool = ui.key == k
  ## `k` was pressed this frame (and again as it repeats): a jump, a shot, a menu's choice.

type
  PadButton* = enum
    ## A game controller's buttons, as the web's standard layout has them: the four on the right
    ## by where they are (`pbA` the lowest -- Xbox's A, PlayStation's cross, Switch's B).
    pbA, pbB, pbX, pbY, pbLeftBumper, pbRightBumper, pbLeftTrigger, pbRightTrigger,
    pbBack, pbStart, pbLeftStick, pbRightStick, pbUp, pbDown, pbLeft, pbRight, pbGuide

  Pad* = object
    ## A game controller as it is now (`pad`): its buttons held, its sticks -1..1 (y down) and
    ## triggers 0..1.
    connected*: bool
    buttons*: set[PadButton]
    leftX*, leftY*, rightX*, rightY*: float
    leftTrigger*, rightTrigger*: float

  RawPad = tuple[buttons: uint32; axes: array[6, float32]]

const PadDead = 0.25     ## (a stick's middle: nothing held -- they rest a little off it)

proc stick(v: float): float =
  ## (a stick's axis with its middle dead, the rest from 0 again)
  if abs(v) < PadDead: 0.0 else: (v - PadDead * sgn(v).float) / (1 - PadDead)

proc held*(p: Pad; b: PadButton): bool = b in p.buttons
proc left*(p: Pad): bool = pbLeft in p.buttons or p.leftX < -0.5
  ## The pad's left: its cross's, or its left stick pushed left.
proc right*(p: Pad): bool = pbRight in p.buttons or p.leftX > 0.5
proc up*(p: Pad): bool = pbUp in p.buttons or p.leftY < -0.5
proc down*(p: Pad): bool = pbDown in p.buttons or p.leftY > 0.5

var
  pads: array[4, RawPad]
  padsBefore: array[4, uint32]   # (each pad's buttons the frame before: `padPressed`)
  padsIdle: array[4, uint32]     # (... when the app last waited)
  padsFrame = -1
  padsAsked = false

when defined(android):
  proc urPads(buttons: ptr uint32; axes: ptr float32; most: cint): cint
    {.importc: "uirelays_pads", cdecl.}
  proc readPads() =
    var b: array[4, uint32]
    var a: array[24, float32]
    discard urPads(addr b[0], addr a[0], 4)
    for i in 0 ..< 4:
      pads[i].buttons = b[i]
      for k in 0 ..< 6: pads[i].axes[k] = a[i * 6 + k]
elif defined(wasm):
  proc rwPads(buttons: ptr uint32; axes: ptr float32; most: cint): cint {.importc: "rw_pads", cdecl.}
  proc readPads() =
    var b: array[4, uint32]
    var a: array[24, float32]
    discard rwPads(addr b[0], addr a[0], 4)
    for i in 0 ..< 4:
      pads[i].buttons = b[i]
      for k in 0 ..< 6: pads[i].axes[k] = a[i * 6 + k]
elif defined(macosx) or defined(ios):
  {.compile("gamepad_apple.m", "-fobjc-arc").}
  {.passL: "-framework GameController".}
  proc applePads(buttons: ptr uint32; axes: ptr float32; most: cint): cint
    {.importc: "retro_apple_pads", cdecl.}
  proc readPads() =
    var b: array[4, uint32]
    var a: array[24, float32]
    discard applePads(addr b[0], addr a[0], 4)
    for i in 0 ..< 4:
      pads[i].buttons = b[i]
      for k in 0 ..< 6: pads[i].axes[k] = a[i * 6 + k]
elif defined(windows):
  type
    XGamepad {.pure.} = object
      wButtons: uint16
      bLeftTrigger, bRightTrigger: uint8
      sThumbLX, sThumbLY, sThumbRX, sThumbRY: int16
    XState {.pure.} = object
      dwPacketNumber: uint32
      gamepad: XGamepad
  # (XInput 9.1.0: in every Windows since Vista -- 1.4 only since 8)
  proc XInputGetState(i: uint32; s: ptr XState): uint32 {.stdcall, winapi: "xinput9_1_0", importc.}
  var padTried: array[4, MonoTime]
  const XBits = [(0x1000'u16, pbA), (0x2000'u16, pbB), (0x4000'u16, pbX), (0x8000'u16, pbY),
                 (0x0100'u16, pbLeftBumper), (0x0200'u16, pbRightBumper), (0x0020'u16, pbBack),
                 (0x0010'u16, pbStart), (0x0040'u16, pbLeftStick), (0x0080'u16, pbRightStick),
                 (0x0001'u16, pbUp), (0x0002'u16, pbDown), (0x0004'u16, pbLeft),
                 (0x0008'u16, pbRight)]
  # (0.99.1) GameInput -- Windows 11's, or its redistributable's -- for a controller XInput does not
  # see (a PlayStation's, a Switch's, any HID one): asked when $RETRO_GAMEINPUT=1 and XInput has none.
  # Its COM interfaces by their places (GameInput.h, the first version): IGameInput's
  # GetCurrentReading 4; IGameInputReading's GetGamepadState 22.
  type
    GiGamepad {.pure.} = object
      buttons: uint32
      leftTrigger, rightTrigger, lx, ly, rx, ry: float32
    GiCom = ptr ptr UncheckedArray[pointer]
  var
    giState = 0                 # (0 not asked, 1 there, -1 none)
    gi: GiCom
  from std/os import getEnv
  proc LoadLibraryW(name: WideCString): pointer {.stdcall, winapi: "kernel32", importc.}
  proc GetProcAddress(m: pointer; name: cstring): pointer {.stdcall, winapi: "kernel32", importc.}
  proc giRead(): (bool, RawPad) =
    if giState == 0:
      giState = -1
      if getEnv("RETRO_GAMEINPUT") == "1":
        let lib = LoadLibraryW(newWideCString("GameInput.dll"))
        let create = if lib != nil: cast[proc (g: ptr GiCom): int32 {.stdcall.}](GetProcAddress(lib, "GameInputCreate"))
                     else: nil
        if create != nil and create(addr gi) >= 0 and gi != nil: giState = 1
    if giState < 0: return
    var reading: GiCom
    let getReading = cast[proc (this: GiCom; kind: uint32; device: pointer; r: ptr GiCom): int32 {.stdcall.}](gi[][4])
    if getReading(gi, 0x00040000'u32, nil, addr reading) < 0 or reading == nil: return   # (GameInputKindGamepad)
    var st: GiGamepad
    let ok = cast[proc (this: GiCom; s: ptr GiGamepad): bool {.stdcall.}](reading[][22])(reading, addr st)
    discard cast[proc (this: GiCom): uint32 {.stdcall.}](reading[][2])(reading)          # (Release)
    if not ok: return
    const GiBits = [(4'u32, pbA), (8'u32, pbB), (0x10'u32, pbX), (0x20'u32, pbY), (0x400'u32, pbLeftBumper),
                    (0x800'u32, pbRightBumper), (2'u32, pbBack), (1'u32, pbStart), (0x1000'u32, pbLeftStick),
                    (0x2000'u32, pbRightStick), (0x40'u32, pbUp), (0x80'u32, pbDown), (0x100'u32, pbLeft),
                    (0x200'u32, pbRight)]
    var b = 0x80000000'u32
    for (bit, pb) in GiBits:
      if (st.buttons and bit) != 0: b = b or (1'u32 shl ord(pb))
    if st.leftTrigger > 0.12: b = b or (1'u32 shl ord(pbLeftTrigger))
    if st.rightTrigger > 0.12: b = b or (1'u32 shl ord(pbRightTrigger))
    (true, (b, [st.lx, -st.ly, st.rx, -st.ry, st.leftTrigger, st.rightTrigger]))

  proc readPads() =
    let now = getMonoTime()
    defer:
      # (no controller XInput sees: GameInput's, when asked for)
      var none = true
      for p in pads:
        if p.buttons != 0: none = false
      if none:
        let (got, p) = giRead()
        if got: pads[0] = p
    for i in 0 ..< 4:
      # (a slot with nothing in it is slow to ask: asked again every two seconds)
      if pads[i].buttons == 0 and padTried[i] != MonoTime() and
         (now - padTried[i]).inMilliseconds < 2000: continue
      var s: XState
      if XInputGetState(uint32(i), addr s) != 0:
        pads[i] = (0'u32, default(array[6, float32]))
        padTried[i] = now
        continue
      var b = 0x80000000'u32
      for (bit, pb) in XBits:
        if (s.gamepad.wButtons and bit) != 0: b = b or (1'u32 shl ord(pb))
      let lt = float32(s.gamepad.bLeftTrigger) / 255
      let rt = float32(s.gamepad.bRightTrigger) / 255
      if lt > 0.12: b = b or (1'u32 shl ord(pbLeftTrigger))
      if rt > 0.12: b = b or (1'u32 shl ord(pbRightTrigger))
      pads[i].buttons = b
      pads[i].axes = [max(-1'f32, float32(s.gamepad.sThumbLX) / 32767),
                      -max(-1'f32, float32(s.gamepad.sThumbLY) / 32767),
                      max(-1'f32, float32(s.gamepad.sThumbRX) / 32767),
                      -max(-1'f32, float32(s.gamepad.sThumbRY) / 32767), lt, rt]
elif defined(linux):
  import std/[posix, os, strutils]
  type
    AbsInfo {.pure.} = object
      value, minimum, maximum, fuzz, flat, resolution: int32
    InputEvent {.pure.} = object
      time: Timeval
      kind, code: uint16
      value: int32
    EvPad = object
      fd: cint
      path: string
      lo, hi: array[6, int32]      # (each axis's range, from the device)
      hatX, hatY: int32
      btn: uint32                  # (its buttons by their codes; the cross as an axis apart)
  const
    EvKey = 1'u16
    EvAbs = 3'u16
    # (the buttons by code: BTN_SOUTH ..., BTN_DPAD_UP ...)
    BtnCodes = [(0x130, pbA), (0x131, pbB), (0x134, pbX), (0x133, pbY), (0x136, pbLeftBumper),
                (0x137, pbRightBumper), (0x138, pbLeftTrigger), (0x139, pbRightTrigger),
                (0x13a, pbBack), (0x13b, pbStart), (0x13c, pbGuide), (0x13d, pbLeftStick),
                (0x13e, pbRightStick), (0x220, pbUp), (0x221, pbDown), (0x222, pbLeft),
                (0x223, pbRight)]
    AbsCodes = [0, 1, 3, 4, 2, 5]   # (ABS_X, ABS_Y, ABS_RX, ABS_RY, ABS_Z, ABS_RZ: our axes' order)
  proc ioc(nr, size: int): culong = culong((2 shl 30) or (size shl 16) or (0x45 shl 8) or nr)
  var
    evPads: array[4, EvPad]
    notPads: seq[string]          # (the devices that are no game controller: not opened again)
    # shortcut: a /dev/input/eventN once found not a pad is not looked at again in this run (a
    # pad plugged in later under that name is not seen); keyed by the device's id if it matters
    scannedAt: MonoTime
  proc openPad(path: string): bool =
    let fd = posix.open(cstring(path), O_RDONLY or O_NONBLOCK)
    if fd < 0: return false
    var keys: array[96, uint8]
    if ioctl(fd, ioc(0x20 + 1, keys.len), addr keys[0]) < 0 or
       (keys[0x130 div 8] and (1'u8 shl (0x130 mod 8))) == 0:   # (no BTN_GAMEPAD: not a pad)
      discard posix.close(fd)
      notPads.add path
      return true
    for slot in evPads.mitems:
      if slot.fd > 0: continue
      slot = EvPad(fd: fd, path: path)
      for i, code in AbsCodes:
        var info: AbsInfo
        if ioctl(fd, ioc(0x40 + code, sizeof(AbsInfo)), addr info) >= 0 and info.maximum > info.minimum:
          slot.lo[i] = info.minimum
          slot.hi[i] = info.maximum
      return true
    discard posix.close(fd)
    true
  proc scanPads() =
    scannedAt = getMonoTime()
    try:
      for kind, path in walkDir("/dev/input"):
        if not path.extractFilename.startsWith("event") or path in notPads: continue
        var known = false
        for p in evPads:
          if p.fd > 0 and p.path == path: known = true
        if not known and not openPad(path): discard
    except OSError: discard
  proc readPads() =
    if scannedAt == MonoTime() or (getMonoTime() - scannedAt).inMilliseconds > 2000: scanPads()
    for i, p in evPads.mpairs:
      if p.fd <= 0:
        pads[i] = (0'u32, default(array[6, float32]))
        continue
      var e: InputEvent
      while true:
        let n = posix.read(p.fd, addr e, sizeof(InputEvent))
        if n != sizeof(InputEvent):
          if n < 0 and errno != EAGAIN and errno != EINTR:   # (unplugged)
            discard posix.close(p.fd)
            p.fd = 0
          break
        if e.kind == EvKey:
          for (code, pb) in BtnCodes:
            if int(e.code) == code:
              if e.value != 0: p.btn = p.btn or (1'u32 shl ord(pb))
              else: p.btn = p.btn and not (1'u32 shl ord(pb))
        elif e.kind == EvAbs:
          if e.code == 0x10: p.hatX = e.value          # (ABS_HAT0X, Y: the cross as an axis)
          elif e.code == 0x11: p.hatY = e.value
          for k, code in AbsCodes:
            if int(e.code) == code and p.hi[k] > p.lo[k]:
              let t = float32(e.value - p.lo[k]) / float32(p.hi[k] - p.lo[k])
              pads[i].axes[k] = if k >= 4: t else: t * 2 - 1
      if p.fd <= 0:
        pads[i] = (0'u32, default(array[6, float32]))
        continue
      var b = p.btn or 0x80000000'u32
      for (bit, on) in [(pbLeft, p.hatX < 0), (pbRight, p.hatX > 0), (pbUp, p.hatY < 0),
                        (pbDown, p.hatY > 0)]:
        if on: b = b or (1'u32 shl ord(bit))
      pads[i].buttons = b
else:
  proc readPads() = discard

proc pollPads() =
  if padsFrame == ui.frameNo: return
  padsFrame = ui.frameNo
  for i in 0 ..< 4: padsBefore[i] = pads[i].buttons
  readPads()

proc padsChanged(): bool {.nimcall.} =
  ## (asked while the app waits: a button pressed, a stick pushed wakes it)
  readPads()
  for i in 0 ..< 4:
    if pads[i].buttons != padsIdle[i] or abs(pads[i].axes[0]) > 0.5 or abs(pads[i].axes[1]) > 0.5:
      result = true
    padsIdle[i] = pads[i].buttons

proc pad*(i = 0): Pad =
  ## Game controller `i` (0..3) as it is now; `connected` false: none there.
  if not padsAsked:
    padsAsked = true
    idlePollers.add padsChanged
  pollPads()
  if i notin 0 .. 3: return
  let r = pads[i]
  result.connected = (r.buttons and 0x80000000'u32) != 0
  if not result.connected: return
  for b in PadButton:
    if (r.buttons and (1'u32 shl ord(b))) != 0: result.buttons.incl b
  result.leftX = stick(r.axes[0])
  result.leftY = stick(r.axes[1])
  result.rightX = stick(r.axes[2])
  result.rightY = stick(r.axes[3])
  result.leftTrigger = clamp(r.axes[4], 0, 1)
  result.rightTrigger = clamp(r.axes[5], 0, 1)

proc padPressed*(b: PadButton; i = 0): bool =
  ## `b` of game controller `i` went down since the frame before: a jump, a menu's choice.
  let p = pad(i)
  i in 0 .. 3 and b in p.buttons and (padsBefore[i] and (1'u32 shl ord(b))) == 0

# ---- sprites ------------------------------------------------------------------------------------------

type
  Sheet* = object
    ## A picture cut into frames of `frameW` x `frameH`, left to right, then down
    ## (`spriteSheet`); `smooth`: drawn smooth when scaled or turned, else each pixel crisp.
    pic*: Bitmap
    frameW*, frameH*: int
    cols*, count*: int
    smooth*: bool

  Sprite* = object
    ## One thing of the game drawn from a sheet (`drawSprites`). All zero is a sprite at 0, 0 the
    ## size of the sheet's frame 0, as it is.
    x*, y*: float        ## its top left, the game's pixels
    w*, h*: float        ## its size (0: the frame's)
    frame*: int          ## the sheet's frame
    angle*: float        ## turned round its middle, radians, clockwise
    flipX*, flipY*: bool ## mirrored across, upside down
    tint*: Color         ## its colors times this one's (alpha 0, as it is by default: none)
    fade*: float         ## 0 all of it shows .. 1 none
    depth*: int          ## drawn over those with less (else in their order)
    hidden*: bool
    fixed*: bool         ## where it is on the screen (a score): the camera does not move it

proc spriteSheet*(pic: Bitmap; frameW = 0; frameH = 0; smooth = false): Sheet =
  ## `pic` cut into frames of `frameW` x `frameH` (0: all of it, one frame).
  let fw = if frameW > 0: frameW elif pic != nil: pic.w else: 1
  let fh = if frameH > 0: frameH elif pic != nil: pic.h else: 1
  result = Sheet(pic: pic, frameW: fw, frameH: fh, smooth: smooth)
  if pic != nil:
    result.cols = max(1, pic.w div fw)
    result.count = result.cols * max(1, pic.h div fh)

proc frameRect*(s: Sheet; frame: int): Rect =
  ## Frame `frame`'s pixels in the sheet's picture.
  let f = clamp(frame, 0, max(0, s.count - 1))
  rect((f mod max(1, s.cols)) * s.frameW, (f div max(1, s.cols)) * s.frameH, s.frameW, s.frameH)

var
  order, orderTmp: seq[int32]      # (the sprites by depth: kept from frame to frame, no memory taken)
  spritesDrawn*: int
    ## How many sprites the last frames drew (counted from 0 by the app when it wants).

proc sortByDepth(sprites: openArray[Sprite]) =
  ## (`order`: the sprites' indexes, by depth then as they come -- a merge, its room kept)
  let n = sprites.len
  order.setLen(n)
  orderTmp.setLen(n)
  for i in 0 ..< n: order[i] = int32(i)
  var width = 1
  while width < n:
    var i = 0
    while i < n:
      let mid = min(i + width, n)
      let hi = min(i + 2 * width, n)
      var a = i
      var b = mid
      var k = i
      while a < mid and b < hi:
        if sprites[order[b]].depth < sprites[order[a]].depth:
          orderTmp[k] = order[b]; inc b
        else:
          orderTmp[k] = order[a]; inc a
        inc k
      while a < mid: orderTmp[k] = order[a]; inc a; inc k
      while b < hi: orderTmp[k] = order[b]; inc b; inc k
      i += 2 * width
    swap(order, orderTmp)
    width *= 2

proc drawOne(sheet: Sheet; s: Sprite; v: GameView) {.inline.} =
  if s.hidden or s.fade >= 1: return
  let w = if s.w > 0: s.w else: float(sheet.frameW)
  let h = if s.h > 0: s.h else: float(sheet.frameH)
  let cx = if s.fixed: 0.0 else: camera.x
  let cy = if s.fixed: 0.0 else: camera.y
  let lw = w * v.k
  let lh = h * v.k
  let mx = v.x + (s.x - cx) * v.k + lw / 2
  let my = v.y + (s.y - cy) * v.k + lh / 2
  let reach = max(lw, lh)          # (off the screen, turned any way: not drawn)
  let a = v.area
  if mx + reach < float(a.x) or my + reach < float(a.y) or mx - reach > float(a.x + a.w) or
     my - reach > float(a.y + a.h): return
  let tint = if s.tint.a == 0: 0xFFFFFFFF'u32
             else: 0xFF000000'u32 or (uint32(s.tint.r) shl 16) or (uint32(s.tint.g) shl 8) or
                   uint32(s.tint.b)
  drawBitmapPart(sheet.pic, frameRect(sheet, s.frame), mx, my, lw, lh, s.angle,
                 int(round(255 * (1 - clamp(s.fade, 0, 1)))), sheet.smooth, s.flipX, s.flipY, tint)
  inc spritesDrawn

proc drawSprites*(sheet: Sheet; sprites: openArray[Sprite]) =
  ## The sprites, from `sheet`'s frames, over what is drawn: by `depth`, else in their order;
  ## only those on the game's screen. One draw for the GPU however many there are.
  if sheet.pic == nil or sprites.len == 0: return
  let v = gameView()
  let clipped = viewOn()
  if clipped: pushClip(v.area)
  var sorted = false
  for s in sprites:
    if s.depth != sprites[0].depth:
      sorted = true
      break
  if sorted:
    sortByDepth(sprites)
    for i in order: drawOne(sheet, sprites[i], v)
  else:
    for s in sprites: drawOne(sheet, s, v)
  if clipped: popClip()

proc drawSprites*(pic: Bitmap; sprites: openArray[Sprite]) =
  ## The sprites, each all of `pic` (one frame).
  drawSprites(spriteSheet(pic), sprites)

proc drawSprite*(sheet: Sheet; s: Sprite) =
  ## One sprite (`drawSprites` with one).
  drawSprites(sheet, [s])

# ---- tile layers ---------------------------------------------------------------------------------------

type
  TileLayer* = object
    ## A grid of the sheet's frames (`tileLayer`): `-1` nothing there. A level's ground, its
    ## walls, what is behind.
    cols*, rows*: int
    size*: int                 ## a tile's side, the game's pixels
    tiles*: seq[int16]

proc tileLayer*(cols, rows, size: int; fill = -1): TileLayer =
  ## `cols` x `rows` tiles of `size` x `size`, all `fill`.
  result = TileLayer(cols: cols, rows: rows, size: size, tiles: newSeq[int16](cols * rows))
  for v in result.tiles.mitems: v = int16(fill)

proc `[]`*(l: TileLayer; col, row: int): int =
  ## The tile at `col`, `row`; -1 outside the layer.
  if col < 0 or row < 0 or col >= l.cols or row >= l.rows: -1 else: int(l.tiles[row * l.cols + col])

proc `[]=`*(l: var TileLayer; col, row: int; t: int) =
  if col >= 0 and row >= 0 and col < l.cols and row < l.rows: l.tiles[row * l.cols + col] = int16(t)

proc tileAt*(l: TileLayer; x, y: float): int =
  ## The tile under the game's point `x`, `y`.
  l[int(floor(x / float(l.size))), int(floor(y / float(l.size)))]

proc drawTiles*(sheet: Sheet; l: TileLayer; x = 0.0; y = 0.0; parallax = 1.0) =
  ## The layer, its top left at the game's `x`, `y`, only the tiles on the screen; `parallax`
  ## below 1 moves it less with the camera (a far background).
  if sheet.pic == nil or l.size <= 0: return
  let v = gameView()
  let clipped = viewOn()
  if clipped: pushClip(v.area)
  let ox = x + camera.x * (1 - parallax)
  let oy = y + camera.y * (1 - parallax)
  let sz = float(l.size)
  let c0 = max(0, int(floor((camera.x - ox) / sz)))
  let r0 = max(0, int(floor((camera.y - oy) / sz)))
  let c1 = min(l.cols - 1, int(floor((camera.x - ox + float(v.w)) / sz)))
  let r1 = min(l.rows - 1, int(floor((camera.y - oy + float(v.h)) / sz)))
  let k = v.k
  for r in r0 .. r1:
    for c in c0 .. c1:
      let t = int(l.tiles[r * l.cols + c])
      if t < 0: continue
      let lx = v.x + (ox + float(c) * sz - camera.x) * k
      let ly = v.y + (oy + float(r) * sz - camera.y) * k
      drawBitmapPart(sheet.pic, frameRect(sheet, t), lx + sz * k / 2, ly + sz * k / 2, sz * k,
                     sz * k, 0, 255, sheet.smooth)
  if clipped: popClip()

# ---- collisions ---------------------------------------------------------------------------------------

proc box*(s: Sprite; sheet: Sheet): tuple[x, y, w, h: float] =
  ## The sprite's box: where it is and its size (its frame's when it has none of its own).
  (s.x, s.y, (if s.w > 0: s.w else: float(sheet.frameW)), (if s.h > 0: s.h else: float(sheet.frameH)))

proc overlaps*(a, b: tuple[x, y, w, h: float]): bool =
  ## Two boxes meet (touching edges do not).
  a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h

proc circlesMeet*(ax, ay, ar, bx, by, br: float): bool =
  ## Two circles -- middles and radii -- meet.
  let dx = ax - bx
  let dy = ay - by
  dx * dx + dy * dy < (ar + br) * (ar + br)

proc solidUnder*(l: TileLayer; b: tuple[x, y, w, h: float]; solid: set[int16] = {}): bool =
  ## A tile of the layer under the box is solid: any tile there (`solid` empty), else those in it.
  let sz = float(l.size)
  for r in int(floor(b.y / sz)) .. int(floor((b.y + b.h - 0.001) / sz)):
    for c in int(floor(b.x / sz)) .. int(floor((b.x + b.w - 0.001) / sz)):
      let t = l[c, r]
      if t >= 0 and (solid.card == 0 or int16(t) in solid): return true

proc moveBy*(l: TileLayer; b: var tuple[x, y, w, h: float]; dx, dy: float;
             solid: set[int16] = {}): tuple[hitX, hitY: bool] =
  ## The box moved by `dx`, `dy` as far as the layer's solid tiles let it, across first, then
  ## down: stopped against a wall (`hitX`), landed or bumped its head (`hitY`). A platformer's
  ## step.
  let sz = float(l.size)
  if dx != 0:
    b.x += dx
    if solidUnder(l, b, solid):
      result.hitX = true
      b.x = if dx > 0: floor((b.x + b.w) / sz) * sz - b.w else: floor(b.x / sz + 1) * sz
  if dy != 0:
    b.y += dy
    if solidUnder(l, b, solid):
      result.hitY = true
      b.y = if dy > 0: floor((b.y + b.h) / sz) * sz - b.h else: floor(b.y / sz + 1) * sz

type
  SpatialGrid* = object
    ## Many things meeting many: each put in the cells of `cell` pixels it covers (`add`), then
    ## only those in the same cells compared (`near`). Its room kept from frame to frame.
    cell*: float
    keys: seq[int64]
    items: seq[int32]
    next: seq[int32]            # (each entry's next in its bucket's chain)
    heads: seq[int32]           # (each bucket's first entry, -1 none)
    built: bool
    marks: seq[int32]
    stamp: int32

proc clear*(g: var SpatialGrid) =
  ## Emptied for this frame's things.
  g.keys.setLen(0)
  g.items.setLen(0)
  g.built = false

proc cellKey(cx, cy: int): int64 = (int64(cx) shl 32) xor int64(cast[uint32](int32(cy)))

proc add*(g: var SpatialGrid; item: int; b: tuple[x, y, w, h: float]) =
  ## Thing `item` (its index of yours) where its box is.
  let c = if g.cell > 0: g.cell else: 64.0
  for cy in int(floor(b.y / c)) .. int(floor((b.y + b.h) / c)):
    for cx in int(floor(b.x / c)) .. int(floor((b.x + b.w) / c)):
      g.keys.add cellKey(cx, cy)
      g.items.add int32(item)
  g.built = false

proc bucket(k: int64; mask: int): int = int((uint64(k) * 0x9E3779B97F4A7C15'u64) shr 40) and mask

proc build(g: var SpatialGrid) =
  ## (the entries chained by bucket: each cell's found at once)
  var n = 16
  while n < 2 * g.keys.len: n *= 2
  g.heads.setLen(n)
  for h in g.heads.mitems: h = -1
  g.next.setLen(g.keys.len)
  var most = -1
  for i in 0 ..< g.keys.len:
    let h = bucket(g.keys[i], n - 1)
    g.next[i] = g.heads[h]
    g.heads[h] = int32(i)
    most = max(most, int(g.items[i]))
  if g.marks.len <= most: g.marks.setLen(most + 1)
  g.built = true

iterator near*(g: var SpatialGrid; b: tuple[x, y, w, h: float]): int =
  ## The things in the cells the box covers, each once (yours to test with `overlaps`).
  if not g.built: build(g)
  let c = if g.cell > 0: g.cell else: 64.0
  inc g.stamp
  let st = g.stamp
  for cy in int(floor(b.y / c)) .. int(floor((b.y + b.h) / c)):
    for cx in int(floor(b.x / c)) .. int(floor((b.x + b.w) / c)):
      let k = cellKey(cx, cy)
      var e = g.heads[bucket(k, g.heads.len - 1)]
      while e >= 0:
        let it = g.items[e]
        if g.keys[e] == k and g.marks[it] != st:
          g.marks[it] = st
          yield int(it)
        e = g.next[e]

# ---- particles ----------------------------------------------------------------------------------------

type
  Particle* = object
    x*, y*, vx*, vy*: float    ## where (the game's pixels) and how fast (pixels a step)
    age*, life*: int           ## steps lived, and how many it lives
    size*: float
    color*: Color

  Particles* = object
    ## Sparks, dust, smoke (`burst`, `step`, `drawParticles`): their room kept.
    items*: seq[Particle]
    gravity*: float            ## added to each one's `vy` a step
    drag*: float               ## each step its speed times 1 - drag

var particleSeed = 0x2545F491'u32

proc rnd(): float =
  particleSeed = particleSeed xor (particleSeed shl 13)
  particleSeed = particleSeed xor (particleSeed shr 17)
  particleSeed = particleSeed xor (particleSeed shl 5)
  float(particleSeed) / 4294967296.0

proc burst*(ps: var Particles; x, y: float; n = 20; speed = 2.0; life = 40; size = 2.0;
            color = color(255, 220, 120); spread = 2 * PI; angle = 0.0) =
  ## `n` particles from `x`, `y`, outwards at up to `speed` (pixels a step) within `spread`
  ## radians of `angle` (all ways by default), each living about `life` steps.
  for i in 0 ..< n:
    let a = angle + (rnd() - 0.5) * spread
    let v = speed * (0.3 + 0.7 * rnd())
    ps.items.add Particle(x: x, y: y, vx: cos(a) * v, vy: sin(a) * v,
                          life: max(1, int(float(life) * (0.6 + 0.8 * rnd()))), size: size,
                          color: color)

proc step*(ps: var Particles) =
  ## One step: each moved, slowed, pulled; those past their life gone.
  var i = 0
  while i < ps.items.len:
    template p: untyped = ps.items[i]
    inc p.age
    if p.age >= p.life:
      ps.items[i] = ps.items[^1]
      ps.items.setLen(ps.items.len - 1)
      continue
    p.vy += ps.gravity
    p.vx *= 1 - ps.drag
    p.vy *= 1 - ps.drag
    p.x += p.vx
    p.y += p.vy
    inc i

proc drawParticles*(ps: Particles) =
  ## Each a small square fading as it ages.
  let v = gameView()
  let clipped = viewOn()
  if clipped: pushClip(v.area)
  for p in ps.items:
    var c = p.color
    c.a = uint8(float(c.a) * (1 - float(p.age) / float(max(1, p.life))))
    if c.a == 0: continue
    fill(gameRect(p.x - p.size / 2, p.y - p.size / 2, p.size, p.size), c)
  if clipped: popClip()
